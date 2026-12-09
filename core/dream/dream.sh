#!/bin/sh
# agent-workflow dream: keeps a project's memory (docs/memory/) accurate from its finished agent sessions.
#
#   dream.sh [dir]              this project: read the sessions not read yet, and update the memory once
#   dream.sh --dry-run [dir]    list the sessions it would read, batch by batch, and stop
#   dream.sh --enable [dir]     add the project to the daily run, and install the schedule once
#   dream.sh --disable [dir]    take it off again
#   dream.sh --all              every enabled project not dreamed in DREAM_EVERY_DAYS; what the schedule runs
#
# One model call per batch returns JSON; this script alone writes the notes, in a staging folder that replaces the
# memory only after every check passes. When docs/ is a repository of its own, it commits the run's notes there, one
# commit a run (DREAM_AUTO_COMMIT=0 leaves them for review); otherwise it never commits: review with git diff.
# docs/dreaming.md has the design.

here="$(cd "$(dirname "$0")" && pwd -P)"
state_base="${DREAM_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/agent-workflow/dream}"
registry="${DREAM_REGISTRY:-${XDG_CONFIG_HOME:-$HOME/.config}/agent-workflow/dream-projects}"
model="${DREAM_MODEL:-sonnet}"
idle_minutes="${DREAM_IDLE_MINUTES:-30}"
budget="${DREAM_BUDGET_USD:-2}"
run_cap="${DREAM_RUN_CAP:-200000}" max_batches="${DREAM_MAX_BATCHES:-2}" keep_backups=10
every_days="${DREAM_EVERY_DAYS:-2}"
tab="$(printf '\t')"

say() { printf 'dream: %s\n' "$*"; }
warn() { printf 'dream: %s\n' "$*" >&2; }

# GNU stat first: on Linux, stat -f means the file system and prints a page before failing.
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1"; }

# A checksum of every file under a folder, names included; empty when there's no folder.
hash_dir() {
    [ -d "$1" ] || return 0
    (cd "$1" && find . -type f | LC_ALL=C sort | while read -r f; do printf '%s\n' "$f" && cat "$f"; done) | cksum
}

# Posted only by scheduled runs, so a blocked or failed one isn't silent.
notify() {
    [ "${DREAM_NOTIFY:-0}" = 1 ] && command -v osascript >/dev/null 2>&1 &&
        osascript -e 'on run a' -e 'display notification (item 1 of a) with title "agent-workflow dream"' -e 'end run' "$1" \
            >/dev/null 2>&1
    return 0
}

# Sets root (the main worktree) and state, from any folder inside the repository. Keyed by the common git folder,
# so every worktree of one repository is one project, with one lock and one memory.
find_project() {
    common="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" ||
        { warn "$1 isn't in a git repository"; return 1; }
    root="$(git -C "$1" worktree list --porcelain | sed -n '1s/^worktree //p')"
    [ -d "$root" ] || { warn "couldn't find the main worktree of $1"; return 1; }
    key="$(cd "$common" && pwd -P | cksum | cut -d ' ' -f 1)"
    state="$state_base/$key"
    mkdir -p "$state/runs" "$state/backups" && chmod 700 "$state_base" "$state" && touch "$state/ledger.tsv" ||
        { warn "couldn't create $state"; return 1; }
    printf '%s\n' "$root" > "$state/project"
    ledger="$state/ledger.tsv"
}

# Where the notes are, which decides how a change is reviewed: gitdir and rel are empty when docs/ is git-ignored
# and no repository of its own, the way install.sh tells private notes apart.
find_memory() {
    docs="$root/docs" mem="$root/docs/memory" docs_repo=""
    real_root="$(cd "$root" && pwd -P)"
    if [ -e "$docs/.git" ]; then
        docs_repo=1
        gitdir="$docs" rel=memory
    elif git -C "$root" check-ignore -q --no-index docs/ 2>/dev/null; then
        gitdir="" rel=""
    else
        gitdir="$root" rel=docs/memory
    fi
}

# mkdir is atomic, so of two runs only one makes the lock. A lock whose run is gone is renamed away, and the run
# checks that what it renamed is still the dead run's lock: another run that found it stale too may have replaced
# it with its own live one, which is then put back. Without a pid yet, a lock under a minute old is live.
take_lock() {
    lock="$state/lock"
    if ! mkdir "$lock" 2>/dev/null; then
        pid="$(cat "$lock/pid" 2>/dev/null)"
        if [ -n "$pid" ]; then
            kill -0 "$pid" 2>/dev/null && return 1
        else
            [ $(($(date +%s) - $(mtime "$lock" 2>/dev/null || echo 0))) -lt 60 ] && return 1
        fi
        mv "$lock" "$state/lock.stale.$$" 2>/dev/null || return 1
        if [ "$(cat "$state/lock.stale.$$/pid" 2>/dev/null)" != "$pid" ]; then
            mv "$state/lock.stale.$$" "$lock" 2>/dev/null || rm -rf "$state/lock.stale.$$"
            return 1
        fi
        rm -rf "$state/lock.stale.$$"
        mkdir "$lock" 2>/dev/null || return 1
    fi
    echo $$ > "$lock/pid"
    trap 'release_lock' EXIT
    trap 'exit 1' INT TERM HUP
}
# Only the run that holds the lock cleans up, so it never removes another run's staging. Digests hold transcript
# text, so they go too.
release_lock() {
    [ "$(cat "$state/lock/pid" 2>/dev/null)" = $$ ] || return 0
    rm -rf "$root/docs/.memory.new" "$state/input.$$" "$state/digest.$$" "$state/digest.$$.rec" "$state/pending.$$" \
        "$state/dry.$$" "$state/dry.$$.sessions" "$state/collect.$$"
    rm -rf "$state/lock"
}

# A run that stopped between the two renames of the swap leaves docs/.memory.old: put it back, or file it away.
recover() {
    old="$docs/.memory.old"
    [ -d "$old" ] || return 0
    if [ -d "$mem" ]; then
        mv "$old" "$state/backups/recovered-$(date +%Y%m%d%H%M%S)" && warn "filed a leftover $old with the backups"
    else
        mv "$old" "$mem" && warn "put back docs/memory from an interrupted run"
    fi
}

# Every session not read yet, oldest first: source, id, file, mark, mtime, from (the mark already read). Oldest
# means by the time of the first line not read yet, as the session recorded it: a file's mtime changes when it's
# copied or touched, and an old session resumed today has new lines from today. Auto memory comes first, since
# it's the state the sessions built on. A session changed in the last idle_minutes may still be running and
# waits; a file shorter than its mark was rewritten and is read again from the start. Claude's auto memory has a
# checksum as its mark and never waits.
collect() {
    git -C "$root" worktree list --porcelain | sed -n 's/^worktree //p' > "$state/worktrees.now"
    # Worktrees seen before still count, so a removed worktree's sessions still map to this project.
    cat "$state/worktrees.now" "$state/worktrees" 2>/dev/null | awk '!seen[$0]++' > "$state/worktrees.new" &&
        mv "$state/worktrees.new" "$state/worktrees"
    # The main folder first: the Claude adapter keys auto memory by it.
    set -- "$root"
    while read -r w; do [ "$w" = "$root" ] || set -- "$@" "$w"; done < "$state/worktrees"
    now="$(date +%s)"
    for src in "$here"/sources/*.sh; do sh "$src" list "$@"; done |
        awk -F '\t' -v OFS='\t' -v now="$now" -v idle="$((idle_minutes * 60))" '
            FILENAME == ARGV[1] { read[$1 FS $2] = $3; next }
            {
                k = $1 FS $2; from = (k in read) ? read[k] : ""
                if ($4 == from) next
                if ($1 == "claude-memory") { print $0, ""; next }
                if (now - $5 < idle) next
                if (from == "" || from + 0 > $4 + 0) from = 0
                print $0, from
            }' "$ledger" - 2>/dev/null > "$state/collect.$$"
    while IFS="$tab" read -r source id file mark mt from; do
        key=""
        if [ "$source" != claude-memory ]; then
            key="$(sh "$here/sources/$source.sh" start "$file" "$from" < /dev/null 2>/dev/null)"
            [ -n "$key" ] || key="$(iso "$mt")"
        fi
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$key" "$source" "$id" "$file" "$mark" "$mt" "$from"
    done < "$state/collect.$$" | LC_ALL=C sort -s -t "$tab" -k 1,1 | cut -f 2-7
    rm -f "$state/collect.$$"
}

# An epoch time as UTC ISO 8601, the way the sessions write theirs, so the two sort together.
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -r "$1" +%Y-%m-%dT%H:%M:%S; }

# One batch: the digests of the pending sessions, oldest first, between markers that carry a random token the
# sessions can't know, up to run_cap bytes. Nothing is cut: a session that doesn't fit is read up to the last
# whole line that does, and the rest waits for the next batch. An auto memory file is read whole or not at all.
# The first session of a batch always gets at least one line, so every batch moves on. Writes the sessions read
# to $1: source, id, the mark read to, from, bytes.
digests() {
    token="$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')"
    total=0
    : > "$1"
    while IFS="$tab" read -r source id file mark _ from; do
        d="$state/digest.$$"
        case "$source" in claude-memory) adapter=claude ;; *) adapter="$source" ;; esac
        sh "$here/sources/$adapter.sh" digest "$file" "${from:-0}" "$mark" > "$d.rec" 2>/dev/null < /dev/null ||
            { rm -f "$d.rec"; continue; }
        # The first line says whether it stopped early and at which line; the texts that fit follow.
        jq -rn --argjson cap "$((run_cap - total))" --argjson force "$([ "$total" -eq 0 ] && echo true || echo false)" '
            reduce inputs as $r ({size: 0, texts: [], last: null, full: false};
                if .full then .
                elif (.size + ($r[1] | utf8bytelength) + 1) <= $cap or ($force and (.texts | length) == 0)
                    then .size += ($r[1] | utf8bytelength) + 1 | .texts += [$r[1]] | .last = $r[0]
                else .full = true end)
            | "\(.full) \(.last // "none")", .texts[]' < "$d.rec" > "$d" 2>/dev/null || { rm -f "$d" "$d.rec"; continue; }
        rm -f "$d.rec"
        read -r full last < "$d"
        # Not one line fits: the session waits for the next batch, and so do the ones after it.
        [ "$full" = true ] && [ "$last" = none ] && { rm -f "$d"; break; }
        to="$mark" && [ "$full" = true ] && to="$last"
        tail -n +2 "$d" > "$d.rec" && mv "$d.rec" "$d"
        size="$(wc -c < "$d" | tr -d ' ')"
        printf '%s\t%s\t%s\t%s\t%s\n' "$source" "$id" "$to" "$from" "$size" >> "$1"
        if [ "$size" -gt 0 ]; then
            printf '\n===== BEGIN %s %s:%s =====\n' "$token" "$source" "$id"
            cat "$d"
            printf '===== END %s %s:%s =====\n' "$token" "$source" "$id"
            total=$((total + size))
        fi
        rm -f "$d"
        [ "$full" = true ] && break
    done
}

# field <i> <jq path>: one field of note i, empty when missing.
field() { jq -r --argjson i "$1" ".notes[\$i]$2 // empty" "$out"; }

# Why note i can't be written, or nothing when it can. One-line fields refuse newlines, so the frontmatter the
# script writes can't be changed from inside a value.
refusal() {
    jq -r --argjson i "$1" '
        def slug: test("^[a-z0-9][a-z0-9-]{0,63}$");
        .notes[$i] as $n
        | ([$n.description, $n.evidence, $n.superseded_by, $n.reason] + ($n.sources // [])
           + [($n.citations // [])[] | .path, .commit]
           | map(select(type == "string")) | any(test("[\n\r]"))) as $newline
        | if ($n.slug | slug | not) then "the slug isn'"'"'t lowercase words and hyphens"
          elif $n.slug == "readme" or $n.slug == "archive" then "the slug is reserved"
          elif $newline then "a one-line field has a line break"
          elif ($n.action | IN("create", "update", "archive") | not) then "its action isn'"'"'t create, update or archive"
          elif $n.action == "archive" then
              (if (($n.superseded_by // "") == "" or ($n.superseded_by | slug)) then empty else "superseded_by isn'"'"'t a slug" end)
          elif (($n.description // "") == "" or ($n.body // "") == "" or $n.type == null or $n.status == null)
              then "it has no description, body, type or status"
          elif ($n.type | IN("architecture", "convention", "lesson", "reference", "gotcha") | not) then "its type isn'"'"'t one of the five"
          elif ($n.status | IN("confirmed", "unverified") | not) then "its status isn'"'"'t confirmed or unverified"
          elif (($n.sources // []) | length) == 0 then "it names no source session"
          elif ($n.sources | all(test("^[a-z-]+:[A-Za-z0-9._-]+$")) | not) then "a source isn'"'"'t <source>:<id>"
          else empty end' "$out"
}

# Secrets and personal data, which never go into memory: common key and token shapes, assignments of secrets,
# email addresses, a 16-digit number on its own (an Indonesian NIK, or a card number), and the words of $scrub.
leaks() {
    grep -E -i -q -e '-----BEGIN [A-Z ]*PRIVATE KEY' -e 'AKIA[0-9A-Z]{16}' -e '(^|[^a-z])sk-[a-z0-9_-]{16,}' \
        -e 'gh[pousr]_[a-z0-9]{30,}' -e 'xox[abprs]-[a-z0-9-]{10,}' -e 'eyJ[a-z0-9_-]{10,}\.[a-z0-9_-]{10,}\.' \
        -e '(password|passwd|secret|token|api[_-]?key)["'"'"' ]*[:=]["'"'"' ]*[^ "'"'"'<$]{6,}' \
        -e '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}' -e '(^|[^0-9])[0-9]{16}([^0-9]|$)' "$1" && return 0
    [ -s "$scrub" ] && grep -F -i -q -f "$scrub" "$1" && return 0
    [ -s "$scrub.names" ] && grep -F -i -w -q -f "$scrub.names" "$1"
}

# The words no note may hold: each scrub-words list, the project's and, when docs/ is a repository of its own,
# its one too, in $1; and in $1.names, the names of the people who made the commits, whole and their first word,
# matched as whole words only, so a first name like Mark doesn't refuse "marker". Bots are left out, and so are
# names under 3 letters. Sets has_list when a scrub-words list has a word.
scrub_words() {
    has_list=0
    for g in "$root" ${docs_repo:+"$docs"}; do
        list="$(git -C "$g" rev-parse --path-format=absolute --git-path info/scrub-words 2>/dev/null)"
        grep '[^[:space:]]' "$list" 2>/dev/null && has_list=1
    done > "$1"
    for g in "$root" ${docs_repo:+"$docs"}; do git -C "$g" log --format='%an%n%cn' 2>/dev/null; done |
        grep -viE '\[bot\]|^github|claude|noreply|^unknown$' | LC_ALL=C sort -u |
        awk 'length($0) >= 3 { print } { split($0, w, " "); if (length(w[1]) >= 3 && w[1] != $0) print w[1] }' > "$1.names"
}

# Whitespace runs as one space, so a quote matches however the line is indented or wrapped.
squash() { tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'; }

# citations <i>: note i's citations as path:line or commit, comma-separated.
citations() { jq -r --argjson i "$1" '[.notes[$i].citations // [] | .[] | if .path then "\(.path):\(.line)" else .commit end] | join(", ")' "$out"; }

# Prints, one per line, each citation of note i whose quote isn't where it says: within 3 lines of the line in a
# file of the repository, or in the commit's message or diff. A model counts lines a little off now and then; a
# quote it made up, or one from another file, still fails.
bad_citations() {
    jq -c --argjson i "$1" '.notes[$i].citations // [] | .[]' "$out" | while read -r c; do
        path="$(printf '%s' "$c" | jq -r '.path // empty')" line="$(printf '%s' "$c" | jq -r '.line // 0')"
        commit="$(printf '%s' "$c" | jq -r '.commit // empty')" quote="$(printf '%s' "$c" | jq -r '.quote // ""' | squash)"
        if [ -n "$path" ]; then
            label="$path:$line"
            case "$path" in
                /* | .. | ../* | */../* | */..) echo "$label is outside the repository"; continue ;;
            esac
            dir="$(cd "$(dirname "$root/$path")" 2>/dev/null && pwd -P)"
            case "$dir/" in "$real_root"/*) ;; *) echo "$label isn't in the repository"; continue ;; esac
            [ -f "$root/$path" ] || { echo "$label isn't in the repository"; continue; }
            case "$line" in "" | *[!0-9]*) echo "$label has no line number"; continue ;; esac
            [ "${#quote}" -ge 8 ] || { echo "$label has no quote of 8 characters or more"; continue; }
            lo=$((line > 3 ? line - 3 : 1))
            sed -n "${lo},$((line + 3))p" "$root/$path" | squash | grep -qF -- "$quote" ||
                echo "$label doesn't have the quoted text within 3 lines"
        elif [ -n "$commit" ]; then
            label="$commit"
            case "$commit" in *[!0-9a-f]*) echo "$label isn't a commit hash"; continue ;; esac
            [ "${#commit}" -ge 7 ] && [ "${#commit}" -le 40 ] || { echo "$label isn't a commit hash"; continue; }
            git -C "$root" cat-file -e "$commit^{commit}" 2>/dev/null || { echo "$label isn't in the history"; continue; }
            [ "${#quote}" -ge 8 ] || { echo "$label has no quote of 8 characters or more"; continue; }
            git -C "$root" show --no-ext-diff --no-textconv --format=%B "$commit" 2>/dev/null | squash | grep -qF -- "$quote" ||
                echo "$label doesn't have the quoted text in its message or diff"
        else
            echo "a citation names no path or commit"
        fi
    done
}

frontmatter() { awk -v k="$2" 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } index($0, k ": ") == 1 { print substr($0, length(k) + 3); exit }' "$1"; }

# mine <slug>: whether the note is just as the dream last wrote it, by the checksums kept in written.tsv and, for a
# note written earlier in this batch, $run/written. A note written before this was kept, by an earlier version or by
# hand, isn't.
mine() {
    want="$(cat "$state/written.tsv" "$run/written" 2>/dev/null | awk -F '\t' -v s="$1" '$1 == s { w = $2 } END { print w }')"
    [ -n "$want" ] && [ "$(cksum < "$staging/$1.md" | cut -d ' ' -f 1)" = "$want" ]
}

write_note() { # <i> <slug> <file> <status> <evidence> <sources>
    {
        printf -- '---\nname: %s\ndescription: %s\ntype: %s\nstatus: %s\nupdated: %s\nevidence: %s\nsources: %s\n---\n\n' \
            "$2" "$(field "$1" .description)" "$(field "$1" .type)" "$4" "$(date +%Y-%m-%d)" "${5:-none}" "$6"
        field "$1" .body
    } > "$3"
}

archive_note() { # <slug> <superseded_by> <reason>
    mkdir -p "$staging/archive" || return 1
    dest="$staging/archive/$1.md"
    [ -e "$dest" ] && dest="$staging/archive/$1-$(date +%Y%m%d%H%M%S).md"
    awk -v d="$(date +%Y-%m-%d)" -v by="$2" -v why="$3" '
        NR > 1 && $0 == "---" && !done { print "archived: " d; if (by != "") print "superseded_by: " by; print "archive_reason: " why; done = 1 }
        /^status: / && !done { print "status: archived"; next }
        { print }' "$staging/$1.md" > "$dest" && rm "$staging/$1.md"
}

# The index, from each note's frontmatter: confirmed notes, then unverified ones under their own heading.
write_index() {
    {
        cat "$here/../templates/memory.md"
        for heading in confirmed unverified; do
            if [ "$heading" = confirmed ]; then printf '\n## Notes\n\n'; else printf '\n## Unverified: hints, not instructions\n\n'; fi
            n=0
            for f in "$staging"/*.md; do
                [ -f "$f" ] && [ "$(basename "$f")" != README.md ] || continue
                [ "$(frontmatter "$f" status)" = "$heading" ] || continue
                # Whose the note is shows in the index: one edited by hand, or kept from before the checksums, is marked.
                by="" && mine "$(basename "$f" .md)" || by=" (maintained by hand)"
                printf -- '- [%s](%s) (%s): %s%s\n' "$(frontmatter "$f" name)" "$(basename "$f")" \
                    "$(frontmatter "$f" type)" "$(frontmatter "$f" description)" "$by"
                n=$((n + 1))
            done
            [ "$n" -gt 0 ] || echo "None."
        done
    } > "$staging/README.md"
}

list_section() { # <title> <file of lines>
    printf '\n## %s\n\n' "$1"
    if [ -s "$2" ]; then sed 's/^/- /' "$2"; else echo "None."; fi
}

dream() {
    find_project "$1" || return 1
    find_memory
    take_lock || { say "another run for $root is still going; skipped"; return 0; }
    recover
    # The schedule fires daily, so a Mac asleep at the hour still catches up the next day, but a project dreams only
    # every_days. Two hours' slack, so a run at 13:05 doesn't push the next one to 13:00 two days later by a day.
    if [ "${scheduled:-0}" = 1 ] && [ -f "$state/last-call" ]; then
        age=$(($(date +%s) - $(mtime "$state/last-call")))
        if [ "$age" -lt $((every_days * 86400 - 7200)) ]; then
            say "dreamed $((age / 3600)) hours ago; the schedule dreams every $every_days days"
            return 0
        fi
    fi
    pending="$state/pending.$$"
    collect > "$pending"
    if [ ! -s "$pending" ]; then
        rm -f "$pending"
        say "no new sessions for $root"
        return 0
    fi
    if [ "$dry_run" = 1 ]; then
        plan
        return 0
    fi
    if [ -n "$gitdir" ]; then
        changes="$(git -C "$gitdir" status --porcelain --untracked-files=all -- "$rel" 2>/dev/null)"
        # The index install.sh adds, as it added it and not committed yet, isn't a change to review.
        [ "$changes" = "?? $rel/README.md" ] && cmp -s "$mem/README.md" "$here/../templates/memory.md" && changes=""
        if [ -n "$changes" ]; then
            rm -f "$pending"
            warn "$mem has changes nobody has committed yet. Review them first: git -C $gitdir diff -- $rel; then commit them, or undo with: git -C $gitdir clean -fd -- $rel; git -C $gitdir restore -- $rel"
            notify "$(basename "$root"): review the last memory changes before the next dream"
            return 1
        fi
    fi
    command -v claude >/dev/null 2>&1 || { warn "the claude command isn't installed; the dream needs it for its model call"; return 1; }

    # Batches until nothing is left or max_batches have run; the rest waits for the next run. All of one run's
    # batches are reviewed as one diff.
    # Folder names sort in run order: a counter kept under the lock, not the pid, which wraps (at 32768 on Linux)
    # and changes length, and so misorders two runs in the same second.
    seqno="$(($(cat "$state/seq" 2>/dev/null || echo 0) + 1))" && echo "$seqno" > "$state/seq"
    runid="$(date +%Y%m%d-%H%M%S)-$(printf %06d "$seqno")" batch=1
    while :; do
        run_batch || return 1
        collect > "$pending"
        [ -s "$pending" ] && [ "$batch" -lt "$max_batches" ] || break
        batch=$((batch + 1))
    done
    autocommit
    left
    rm -f "$pending"
    for d in backups runs; do
        # By run, not by batch: a run's batches share its date, time and number, so a long run keeps every report.
        ls -1 "$state/$d" | sort -r | awk -F - -v keep="$keep_backups" '{ k = $1 "-" $2 "-" $3; if (!(k in seen)) seen[k] = ++n; if (seen[k] > keep) print }' |
            while read -r b; do rm -rf "${state:?}/$d/$b"; done
    done
}

# The run's notes, committed in docs/'s own repository, so a run never waits on a review: skim git log and revert a
# bad commit. The gate made sure docs/memory held nothing else when the run started, and the second hash that
# nobody changed it meanwhile, so the commit is the dream's own. Memory in the project's own repository is left for
# review, since a commit there would land on whatever branch is checked out. The repository's hooks still run. The
# author is "agent-workflow dream", so git log tells its commits from the maintainer's; the committer stays the
# repository's own user.
autocommit() {
    [ "${DREAM_AUTO_COMMIT:-1}" = 1 ] && [ -n "$docs_repo" ] || return 0
    [ -n "$(git -C "$gitdir" status --porcelain --untracked-files=all -- "$rel" 2>/dev/null)" ] || return 0
    if git -C "$gitdir" add -A -- "$rel" &&
        git -C "$gitdir" commit -q --author="agent-workflow dream <$(git -C "$gitdir" config user.email)>" \
            -m "docs: update the memory from finished sessions" \
            -m "Written by agent-workflow dream; each batch's report is in $state/runs." -- "$rel" > "$state/commit.log" 2>&1; then
        say "committed the notes in $gitdir as $(git -C "$gitdir" rev-parse --short HEAD); undo with: git -C $gitdir revert HEAD"
    else
        warn "couldn't commit the notes; review and commit them yourself: git -C $gitdir diff --cached -- $rel. Git said:"
        sed 's/^/  /' "$state/commit.log" >&2
        notify "$(basename "$root"): the dream couldn't commit its notes; review them"
    fi
    rm -f "$state/commit.log"
}

# What's still pending after a run. Claude Code deletes a transcript some weeks after it last changed (30 days
# unless cleanupPeriodDays says otherwise), so a session left waiting that long is lost: past 20 days, say so.
left() {
    n="$(grep -vc "^claude-memory$tab" "$pending")"
    [ "$n" -gt 0 ] || return 0
    oldest="$(grep -v "^claude-memory$tab" "$pending" | cut -f 5 | sort -n | head -n 1)"
    days=$((($(date +%s) - oldest) / 86400))
    say "$n session(s) wait for the next run; the oldest last changed $days day(s) ago"
    if [ "$days" -ge 20 ]; then
        warn "a session waiting since $days days ago may be deleted by Claude Code at 30; run agent-workflow dream again, or raise DREAM_MAX_BATCHES"
        notify "$(basename "$root"): sessions $days days old wait to be read; run the dream again"
    fi
}

# --dry-run: the batches the pending sessions make, read into a copy of the ledger, so nothing is marked read and
# no model is called. Only the first max_batches run now.
plan() {
    cp "$ledger" "$state/dry.$$" && ledger="$state/dry.$$"
    b=1
    while [ -s "$pending" ] && [ "$b" -le 100 ]; do
        when="this run" && [ "$b" -gt "$max_batches" ] && when="a later run"
        say "batch $b ($when):"
        digests "$state/dry.$$.sessions" < "$pending" > /dev/null
        awk -F '\t' '{ if ($1 == "claude-memory") printf "  %s:%s, %d bytes\n", $1, $2, $5
                       else printf "  %s:%s, lines %s-%s, %d bytes\n", $1, $2, $4, $3, $5 }' "$state/dry.$$.sessions"
        [ -s "$state/dry.$$.sessions" ] || { say "  nothing could be read"; break; }
        mark_read "$state/dry.$$.sessions"
        collect > "$pending"
        b=$((b + 1))
    done
    rm -f "$state/dry.$$" "$state/dry.$$.sessions" "$pending"
}

# One batch: the model call on the sessions that fit, then the checks, the swap and the ledger.
run_batch() {
    ts="$runid-$(printf %03d "$batch")" run="$state/runs/$ts"
    before="$(hash_dir "$mem")"
    mkdir -p "$run" || return 1
    input="$state/input.$$"
    {
        cat "$here/prompt.md"
        printf '\n## Recent history of the repository\n\n'
        git -C "$root" log -n 40 --date=short --format='%h %ad %s' --name-only 2>/dev/null | head -n 400
        printf '\n## Sessions\n'
        digests "$run/sessions.tsv" < "$pending"
    } > "$input"
    if ! grep -q '===== BEGIN ' "$input"; then
        rm -f "$input"
        # Sessions with nothing to read, only tool calls say: marked read with no model call.
        mark_read "$run/sessions.tsv"
        say "the new sessions held no text to read; marked them read"
        return 0
    fi

    out="$run/output.json"
    # What the schedule counts from: a model call, the only part that costs.
    touch "$state/last-call"
    say "batch $batch: reading $(wc -l < "$run/sessions.tsv" | tr -d ' ') session(s) with $model"
    (cd "$root" && claude -p --model "$model" --safe-mode --restricted --strict-mcp-config --tools Read,Grep,Glob \
        --permission-mode dontAsk --no-session-persistence --output-format json --max-budget-usd "$budget" \
        --json-schema "$(cat "$here/schema.json")" < "$input") > "$run/response.json" 2> "$run/model.err"
    status=$?
    rm -f "$input"
    if [ "$status" -ne 0 ] || ! jq -e '.is_error != true' "$run/response.json" >/dev/null 2>&1 ||
        ! jq -e '(.structured_output // (.result | fromjson))
                 | (.notes | type) == "array" and (.conflicts | type) == "array"
                   and (.unverified_claims | type) == "array" and (.proposals | type) == "array"' \
            "$run/response.json" > /dev/null 2>&1; then
        warn "the model call failed or returned no usable answer; nothing changed in this batch, and the next run reads the same sessions. See $run/"
        notify "$(basename "$root"): the dream failed; see $run"
        return 1
    fi
    jq '.structured_output // (.result | fromjson)' "$run/response.json" > "$out"

    apply || {
        rm -rf "$staging" "$run/check" "$run/scrub" "$run/scrub.names"
        warn "nothing changed in this batch, and the next run reads the same sessions. See $run/"
        notify "$(basename "$root"): the dream failed; see $run"
        return 1
    }
    mark_read "$run/sessions.tsv"
    # The checksums of the notes this batch wrote, the newest for each slug, kept with the ledger.
    cat "$state/written.tsv" "$run/written" 2>/dev/null |
        awk -F '\t' -v OFS='\t' '{ w[$1] = $2 } END { for (s in w) print s, w[s] }' | LC_ALL=C sort > "$state/written.new" &&
        mv "$state/written.new" "$state/written.tsv"
    report
    # The answer can quote refused secrets, and the scrub list is private: only the report stays.
    rm -f "$run/check" "$run/scrub" "$run/scrub.names" "$out" "$run/response.json"
}

# Builds the new memory in docs/.memory.new, beside the old on the same disk, checks it, and swaps it in.
apply() {
    staging="$docs/.memory.new"
    rm -rf "$staging"
    if [ -d "$mem" ]; then
        mkdir -p "$staging" && cp -Rp "$mem/." "$staging/" || { warn "couldn't stage the memory in $staging"; return 1; }
    else
        mkdir -p "$staging" || { warn "couldn't create $staging"; return 1; }
    fi
    scrub="$run/scrub" && scrub_words "$scrub"
    (cd "$staging" && ls -1 ./*.md archive/*.md 2>/dev/null) | sed 's|^\./||; s|^archive/||; s|\.md$||' | grep -vx README | sort -u > "$run/before"
    : > "$run/created" && : > "$run/updated" && : > "$run/archived" && : > "$run/refused" && : > "$run/downgraded" &&
        : > "$run/proposed" && : > "$run/written"
    n="$(jq '.notes | length' "$out")" i=0
    while [ "$i" -lt "$n" ]; do
        slug="$(field "$i" .slug)" action="$(field "$i" .action)" why="$(field "$i" .reason)"
        no="$(refusal "$i")"
        # A refused note is named by its slug, unless the slug itself looks like a secret: the report is kept.
        printf '%s\n' "$slug" > "$run/check"
        named="$slug" && { [ -z "$slug" ] || leaks "$run/check"; } && named="note $i"
        if [ -n "$no" ]; then
            printf '%s: %s\n' "$named" "$no" >> "$run/refused"
            i=$((i + 1)) && continue
        fi
        # Every field that reaches a file, the archive's reason and the slug included.
        jq -r --argjson i "$i" '.notes[$i] | [.slug, .description, .evidence, .body, .reason, .superseded_by]
            + [(.citations // [])[] | .path, .commit] | map(. // "" | tostring) | join("\n")' "$out" > "$run/check"
        if leaks "$run/check"; then
            printf '%s: it looks like it holds a secret or personal data\n' "$named" >> "$run/refused"
            i=$((i + 1)) && continue
        fi
        file="$staging/$slug.md"
        # A note someone edited is theirs: the change is proposed in the report, and the note left as it is.
        if [ -f "$file" ] && ! mine "$slug"; then
            printf '%s: %s, %s\n' "$slug" "$action" "$why" >> "$run/proposed"
            if [ "$action" != archive ]; then
                { printf '\n### %s\n\n%s\n\n' "$slug" "$(field "$i" .description)" && field "$i" .body; } >> "$run/proposed.md"
            fi
            i=$((i + 1)) && continue
        fi
        if [ "$action" = archive ]; then
            if [ -f "$file" ]; then
                archive_note "$slug" "$(field "$i" .superseded_by)" "$why" || return 1
                printf '%s: %s\n' "$slug" "$why" >> "$run/archived"
            else
                printf '%s: archive of a note that isn'"'"'t there\n' "$slug" >> "$run/refused"
            fi
            i=$((i + 1)) && continue
        fi
        status="$(field "$i" .status)" evidence="$(field "$i" .evidence)" cited="$(citations "$i")"
        [ -n "$cited" ] && evidence="$cited${evidence:+; $evidence}"
        if [ "$status" = confirmed ]; then
            bad="$(bad_citations "$i" | paste -sd ';' - | sed 's/;/; /g')"
            if [ -z "$cited" ]; then
                status=unverified
                printf '%s: it cites no file line or commit\n' "$slug" >> "$run/downgraded"
            elif [ -n "$bad" ]; then
                status=unverified evidence="$evidence (not found: $bad)"
                printf '%s: %s\n' "$slug" "$bad" >> "$run/downgraded"
            fi
        fi
        new="$(field "$i" '.sources | join(", ")')"
        if [ -f "$file" ]; then
            # Old sources first, then the new ones not already there.
            sources="$(printf '%s, %s\n' "$(frontmatter "$file" sources)" "$new" | tr ',' '\n' | sed 's/^ *//; s/ *$//' |
                awk 'NF && !seen[$0]++' | paste -sd ',' - | sed 's/,/, /g')"
            list="$run/updated"
        else
            sources="$new" list="$run/created"
        fi
        write_note "$i" "$slug" "$file" "$status" "$evidence" "$sources" || return 1
        printf '%s\t%s\n' "$slug" "$(cksum < "$file" | cut -d ' ' -f 1)" >> "$run/written"
        # How many sessions back the note, for the review: each counted once, and auto memory files aren't sessions.
        sessions="$(printf '%s\n' "$sources" | tr ',' '\n' | sed 's/^ *//; s/ *$//' |
            awk 'NF && !/^claude-memory:/ && !seen[$0]++' | wc -l | tr -d ' ')"
        case "$sessions" in 0) sessions="" ;; 1) sessions=" (1 session)" ;; *) sessions=" ($sessions sessions)" ;; esac
        printf '%s%s: %s\n' "$slug" "$sessions" "$why" >> "$list"
        i=$((i + 1))
    done
    write_index || return 1

    # Nothing is lost: every note there before is still a note or in the archive.
    while read -r s; do
        [ -f "$staging/$s.md" ] || [ -n "$(ls "$staging/archive/$s".md "$staging/archive/$s"-*.md 2>/dev/null)" ] ||
            { warn "the new memory lost $s.md"; return 1; }
    done < "$run/before"
    # Someone may have edited the memory while the model ran; their change wins, and this run is dropped.
    [ "$(hash_dir "$mem")" = "$before" ] || { warn "$mem changed during the run"; return 1; }

    old="$docs/.memory.old"
    if [ -d "$mem" ]; then mv "$mem" "$old" || { warn "couldn't move $mem aside"; return 1; }; fi
    mv "$staging" "$mem" || {
        [ -d "$old" ] && mv "$old" "$mem"
        warn "couldn't move the new memory into $mem"
        return 1
    }
    if [ -d "$old" ]; then mv "$old" "$state/backups/$ts" || warn "couldn't file the old memory with the backups; it's in $old"; fi
    return 0
}

# Records each session read, at the mark it was read to; written whole and renamed, so it's never half written.
mark_read() {
    awk -F '\t' -v OFS='\t' 'FILENAME == ARGV[1] { done[$1 FS $2] = $3; next }
        ($1 FS $2) in done { next } { print }
        END { for (k in done) { split(k, p, FS); print p[1], p[2], done[k] } }' "$1" "$ledger" 2>/dev/null |
        LC_ALL=C sort > "$ledger.new" && mv "$ledger.new" "$ledger"
}

# withheld <file> <list>: the model's list, one item a line, with each item leaks() matches withheld. While
# explaining why it kept nothing, the model can quote a secret from a session, more so now that failed commands'
# output reaches it; the report is kept, so its lists get the same check as a note.
withheld() {
    jq -r "$2[] | gsub(\"[\\r\\n]+\"; \" \")" "$out" | while IFS= read -r item; do
        printf '%s\n' "$item" > "$1.one"
        if leaks "$1.one"; then echo "[withheld: looked like a secret or personal data]"; else printf '%s\n' "$item"; fi
    done > "$1"
    rm -f "$1.one"
}

report() {
    r="$run/report.md"
    {
        printf '# Dream: %s, %s\n\n' "$(basename "$root")" "$ts"
        printf 'Model %s, cost $%s.\n' "$model" "$(jq -r '.total_cost_usd // "?"' "$run/response.json")"
        [ "$has_list" = 1 ] ||
            printf '\nNo scrub-words list has a word, so names were checked only against the commit authors. Add the words to keep out, such as real names, one per line, to %s.\n' \
                "$(git -C "$root" rev-parse --path-format=absolute --git-path info/scrub-words)"
        awk -F '\t' '{ if ($1 == "claude-memory") printf "%s:%s\n", $1, $2; else printf "%s:%s, lines %s-%s\n", $1, $2, $4, $3 }' \
            "$run/sessions.tsv" > "$run/read"
        list_section "Sessions read" "$run/read"
        list_section "Created" "$run/created"
        list_section "Updated" "$run/updated"
        list_section "Archived" "$run/archived"
        list_section "Kept as unverified: evidence not found" "$run/downgraded"
        list_section "Refused" "$run/refused"
        list_section "Proposed changes to notes someone edited, left as they are" "$run/proposed"
        [ -s "$run/proposed.md" ] && cat "$run/proposed.md"
        withheld "$run/claims" '.unverified_claims' && list_section "Claims not kept, or not verified" "$run/claims"
        withheld "$run/conflicts" '.conflicts' && list_section "Conflicts for the maintainer" "$run/conflicts"
        withheld "$run/proposals" '.proposals' && list_section "Proposals for the principles or decisions" "$run/proposals"
        # The index loads in every session. Past Claude Code's own limit for MEMORY.md, it's time to consolidate.
        lines="$(wc -l < "$mem/README.md" | tr -d ' ')" bytes="$(wc -c < "$mem/README.md" | tr -d ' ')"
        if [ "$lines" -gt 200 ] || [ "$bytes" -gt 25600 ]; then
            printf '\n## Memory is large\n\nThe index is %s lines and %s bytes, over 200 lines or 25 KB, and every session reads it. Time to merge, link or drop notes.\n' "$lines" "$bytes"
            warn "the memory index is $lines lines and $bytes bytes, over 200 lines or 25 KB; see the report"
        fi
        printf '\n## Review\n\n'
        if [ -n "$gitdir" ]; then
            printf 'git -C %s diff -- %s\nUndo: git -C %s clean -fd -- %s; git -C %s restore -- %s\n' \
                "$gitdir" "$rel" "$gitdir" "$rel" "$gitdir" "$rel"
        else
            printf 'The notes are in a git-ignored folder, so there is no diff.'
            [ -d "$state/backups/$ts" ] && printf ' The memory before this run is in %s.' "$state/backups/$ts"
            printf '\n'
        fi
    } > "$r"
    say "$(wc -l < "$run/created" | tr -d ' ') created, $(wc -l < "$run/updated" | tr -d ' ') updated, $(wc -l < "$run/archived" | tr -d ' ') archived, $(wc -l < "$run/refused" | tr -d ' ') refused. Report: $r"
    [ -s "$run/conflicts" ] && notify "$(basename "$root"): the dream found conflicts for you; see $r"
    return 0
}

# The daily run: launchd on macOS, which runs a missed run after the Mac wakes; a cron line elsewhere.
schedule() {
    command="$here/dream.sh --all"
    if [ "$(uname)" = Darwin ]; then
        plist="$HOME/Library/LaunchAgents/com.agent-workflow.dream.plist"
        [ -e "$plist" ] && return 0
        mkdir -p "$(dirname "$plist")" "$state_base" && cat > "$plist" <<EOF || { warn "couldn't write $plist"; return 1; }
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.agent-workflow.dream</string>
  <key>ProgramArguments</key><array><string>/bin/sh</string><string>$here/dream.sh</string><string>--all</string></array>
  <key>EnvironmentVariables</key><dict><key>PATH</key><string>$PATH</string></dict>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>${DREAM_HOUR:-13}</integer><key>Minute</key><integer>0</integer></dict>
  <key>StandardOutPath</key><string>$state_base/schedule.log</string>
  <key>StandardErrorPath</key><string>$state_base/schedule.log</string>
</dict>
</plist>
EOF
        launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null &&
            say "scheduled a daily run at ${DREAM_HOUR:-13}:00 ($plist); its log is $state_base/schedule.log" ||
            warn "wrote $plist, but launchctl couldn't load it; run: launchctl bootstrap gui/$(id -u) $plist"
    else
        say "to run it daily, add this line with crontab -e:"
        printf '  0 %s * * * PATH="%s" %s >> %s/schedule.log 2>&1\n' "${DREAM_HOUR:-13}" "$PATH" "$command" "$state_base"
    fi
}

enable() {
    find_project "$1" || return 1
    mkdir -p "$(dirname "$registry")" || return 1
    grep -qxF "$root" "$registry" 2>/dev/null || { printf '%s\n' "$root" >> "$registry" && say "added $root to the daily run"; }
    schedule
}

disable() {
    find_project "$1" || return 1
    [ -f "$registry" ] && grep -vxF "$root" "$registry" > "$registry.new"; mv "$registry.new" "$registry" 2>/dev/null
    say "took $root off the daily run"
    [ -s "$registry" ] || [ ! -e "$HOME/Library/LaunchAgents/com.agent-workflow.dream.plist" ] ||
        say "no project is left; to remove the schedule: launchctl bootout gui/$(id -u)/com.agent-workflow.dream && rm ~/Library/LaunchAgents/com.agent-workflow.dream.plist"
}

dream_all() {
    [ -s "$registry" ] || { say "no project is enabled; run agent-workflow dream --enable in one"; return 0; }
    failed=0
    while read -r p; do
        [ -n "$p" ] || continue
        say "== $p"
        (dream "$p" < /dev/null) || failed=1
    done < "$registry"
    return "$failed"
}

command -v jq >/dev/null 2>&1 || { warn "jq isn't installed; the dream needs it"; exit 1; }
dry_run=0
case "${1:-}" in
    --dry-run) dry_run=1 && dream "${2:-.}" ;;
    --enable) enable "${2:-.}" ;;
    --disable) disable "${2:-.}" ;;
    --all) scheduled=1 DREAM_NOTIFY=1 dream_all ;;
    -h | --help) sed -n '3,8p' "$0" | sed 's/^# \{0,1\}//' ;;
    -*) sed -n '3,8p' "$0" | sed 's/^# \{0,1\}//' >&2 && exit 2 ;;
    *) dream "${1:-.}" ;;
esac
