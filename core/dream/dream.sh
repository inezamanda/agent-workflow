#!/bin/sh
# agent-workflow dream: keeps a project's memory (docs/memory/) accurate from its finished agent sessions.
#
#   dream.sh [dir]              this project: read the sessions not read yet, and update the memory once
#   dream.sh --dry-run [dir]    list the sessions it would read, and stop
#   dream.sh --enable [dir]     add the project to the daily run, and install the schedule once
#   dream.sh --disable [dir]    take it off again
#   dream.sh --all              every enabled project; what the schedule runs
#
# One model call per run returns JSON; this script alone writes the notes, in a staging folder that replaces the
# memory only after every check passes. It never commits: review with git diff. docs/dreaming.md has the design.

here="$(cd "$(dirname "$0")" && pwd -P)"
state_base="${DREAM_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/agent-workflow/dream}"
registry="${DREAM_REGISTRY:-${XDG_CONFIG_HOME:-$HOME/.config}/agent-workflow/dream-projects}"
model="${DREAM_MODEL:-sonnet}"
idle_minutes="${DREAM_IDLE_MINUTES:-30}"
budget="${DREAM_BUDGET_USD:-2}"
session_cap=24000 run_cap=200000 keep_backups=10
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
}

# Where the notes are, which decides how a change is reviewed: gitdir and rel are empty when docs/ is git-ignored
# and no repository of its own, the way install.sh tells private notes apart.
find_memory() {
    docs="$root/docs" mem="$root/docs/memory"
    if [ -e "$docs/.git" ]; then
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
    rm -rf "$root/docs/.memory.new" "$state/input.$$" "$state/digest.$$" "$state/digest.$$.cut" "$state/pending.$$"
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

# Every session not read yet, oldest first: source, id, file, mark, mtime, from (the mark already read). A session
# changed in the last idle_minutes may still be running and waits; a file shorter than its mark was rewritten
# and is read again from the start. Claude's auto memory has a checksum as its mark and never waits.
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
                if ($1 == "claude-memory") { print $0, "", 0; next }
                if (now - $5 < idle) next
                if (from == "" || from + 0 > $4 + 0) from = 0
                print $0, from, $5
            }' "$state/ledger.tsv" - 2>/dev/null | sort -t "$tab" -k 7,7n | cut -f 1-6
}

# The digests of the pending sessions, between markers that carry a random token the sessions can't know, cut to
# session_cap each and run_cap in all; what doesn't fit waits for the next run. Writes the sessions read to $1.
digests() {
    token="$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')"
    total=0
    : > "$1"
    while IFS="$tab" read -r source id file mark _ from; do
        d="$state/digest.$$"
        case "$source" in claude-memory) adapter=claude ;; *) adapter="$source" ;; esac
        sh "$here/sources/$adapter.sh" digest "$file" "${from:-0}" "$mark" > "$d" 2>/dev/null || { rm -f "$d"; continue; }
        size="$(wc -c < "$d" | tr -d ' ')"
        if [ "$size" -gt "$session_cap" ]; then
            { head -c 6000 "$d" && printf '\n[... cut ...]\n' && tail -c 18000 "$d"; } > "$d.cut" && mv "$d.cut" "$d"
            size="$(wc -c < "$d" | tr -d ' ')"
        fi
        if [ "$total" -gt 0 ] && [ $((total + size)) -gt "$run_cap" ]; then
            rm -f "$d"
            break
        fi
        printf '%s\t%s\t%s\t%s\n' "$source" "$id" "$mark" "$from" >> "$1"
        [ "$size" -gt 0 ] || { rm -f "$d"; continue; }
        printf '\n===== BEGIN %s %s:%s =====\n' "$token" "$source" "$id"
        cat "$d"
        printf '\n===== END %s %s:%s =====\n' "$token" "$source" "$id"
        total=$((total + size))
        rm -f "$d"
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
           | map(select(. != null)) | any(test("[\n\r]"))) as $newline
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
          elif $n.status == "confirmed" and (($n.evidence // "") == "") then "it'"'"'s confirmed with no evidence"
          else empty end' "$out"
}

# Secrets and personal data, which never go into memory: common key and token shapes, assignments of secrets,
# email addresses, and the scrub list's words when it has any.
leaks() {
    grep -E -i -q -e '-----BEGIN [A-Z ]*PRIVATE KEY' -e 'AKIA[0-9A-Z]{16}' -e '(^|[^a-z])sk-[a-z0-9_-]{16,}' \
        -e 'gh[pousr]_[a-z0-9]{30,}' -e 'xox[abprs]-[a-z0-9-]{10,}' -e 'eyJ[a-z0-9_-]{10,}\.[a-z0-9_-]{10,}\.' \
        -e '(password|passwd|secret|token|api[_-]?key)["'"'"' ]*[:=]["'"'"' ]*[^ "'"'"'<$]{6,}' \
        -e '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}' "$1" && return 0
    [ -s "$scrub" ] && grep -F -i -q -f "$scrub" "$1"
}

# Prints each path or commit cited in evidence that the repository doesn't have. Only path:line counts as a cited
# path: evidence often mentions other paths in passing ("replaced data/notes.json"), which needn't exist. Commits
# are 7 to 40 hex digits with a letter among them, so a word like "added" or a year isn't taken for one.
# Whether evidence cites anything the script can check: a path:line, or a commit.
cites() { printf '%s\n' "$1" | grep -Eo '[A-Za-z0-9_./-]+:[0-9]+|[0-9a-f]{7,40}' | grep -Eq ':[0-9]|[a-f]'; }

missing_evidence() {
    printf '%s\n' "$1" | tr ' ,;()`"' '\n\n\n\n\n\n\n' | sed 's/[.:]*$//' | while read -r w; do
        case "$w" in
            "" | http*://*) continue ;;
        esac
        case "$w" in
            *[!0-9a-f]*) ;;
            *[a-f]*)
                if [ "${#w}" -ge 7 ] && [ "${#w}" -le 40 ]; then
                    git -C "$root" cat-file -e "$w^{commit}" 2>/dev/null || printf '%s\n' "$w"
                    continue
                fi ;;
        esac
        case "$w" in
            *:[0-9]*)
                p="${w%%:*}"
                [ -e "$root/$p" ] || printf '%s\n' "$p" ;;
        esac
    done
}

frontmatter() { awk -v k="$2" 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } index($0, k ": ") == 1 { print substr($0, length(k) + 3); exit }' "$1"; }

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
                printf -- '- [%s](%s) (%s): %s\n' "$(frontmatter "$f" name)" "$(basename "$f")" \
                    "$(frontmatter "$f" type)" "$(frontmatter "$f" description)"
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
    ts="$(date +%Y%m%d-%H%M%S)-$$" run="$state/runs/$ts"
    pending="$state/pending.$$"
    collect > "$pending"
    if [ ! -s "$pending" ]; then
        rm -f "$pending"
        say "no new sessions for $root"
        return 0
    fi
    if [ "$dry_run" = 1 ]; then
        say "would read, oldest first:"
        while IFS="$tab" read -r source id file mark _ from; do
            printf '  %s:%s  %s  lines %s-%s\n' "$source" "$id" "$file" "$from" "$mark"
        done < "$pending"
        rm -f "$pending"
        return 0
    fi
    if [ -n "$gitdir" ] && [ -n "$(git -C "$gitdir" status --porcelain --untracked-files=all -- "$rel" 2>/dev/null)" ]; then
        rm -f "$pending"
        warn "$mem has changes nobody has committed yet. Review them first: git -C $gitdir diff -- $rel; then commit them, or undo with: git -C $gitdir clean -fd -- $rel; git -C $gitdir restore -- $rel"
        notify "$(basename "$root"): review the last memory changes before the next dream"
        return 1
    fi
    before="$(hash_dir "$mem")"
    mkdir -p "$run" || return 1
    command -v claude >/dev/null 2>&1 || { warn "the claude command isn't installed; the dream needs it for its model call"; return 1; }

    input="$state/input.$$"
    {
        cat "$here/prompt.md"
        printf '\n## Recent history of the repository\n\n'
        git -C "$root" log -n 40 --date=short --format='%h %ad %s' --name-only 2>/dev/null | head -n 400
        printf '\n## Sessions\n'
        digests "$run/sessions.tsv" < "$pending"
    } > "$input"
    rm -f "$pending"
    if ! grep -q '===== BEGIN ' "$input"; then
        # Sessions with nothing to read, only tool calls say: marked read with no model call.
        mark_read "$run/sessions.tsv"
        say "the new sessions held no text to read; marked them read"
        return 0
    fi

    out="$run/output.json"
    say "reading $(wc -l < "$run/sessions.tsv" | tr -d ' ') session(s) with $model"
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
        warn "the model call failed or returned no usable answer; nothing changed, and the next run reads the same sessions. See $run/"
        notify "$(basename "$root"): the dream failed; see $run"
        return 1
    fi
    jq '.structured_output // (.result | fromjson)' "$run/response.json" > "$out"

    apply || {
        rm -rf "$staging" "$run/check" "$run/scrub"
        warn "nothing changed, and the next run reads the same sessions. See $run/"
        notify "$(basename "$root"): the dream failed; see $run"
        return 1
    }
    mark_read "$run/sessions.tsv"
    report
    # The answer can quote refused secrets, and the scrub list is private: only the report stays.
    rm -f "$run/check" "$run/scrub" "$out" "$run/response.json"
    for d in backups runs; do
        ls -1 "$state/$d" | sort -r | tail -n "+$((keep_backups + 1))" | while read -r b; do rm -rf "${state:?}/$d/$b"; done
    done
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
    scrub="$run/scrub" && grep '[^[:space:]]' "$(git -C "$root" rev-parse --path-format=absolute --git-path info/scrub-words)" > "$scrub" 2>/dev/null
    (cd "$staging" && ls -1 ./*.md archive/*.md 2>/dev/null) | sed 's|^\./||; s|^archive/||; s|\.md$||' | grep -vx README | sort -u > "$run/before"
    : > "$run/created" && : > "$run/updated" && : > "$run/archived" && : > "$run/refused" && : > "$run/downgraded"
    n="$(jq '.notes | length' "$out")" i=0
    while [ "$i" -lt "$n" ]; do
        slug="$(field "$i" .slug)" action="$(field "$i" .action)" why="$(field "$i" .reason)"
        no="$(refusal "$i")"
        if [ -n "$no" ]; then
            printf '%s: %s\n' "${slug:-note $i}" "$no" >> "$run/refused"
            i=$((i + 1)) && continue
        fi
        # Every field that reaches a file, the archive's reason and the slug included.
        jq -r --argjson i "$i" '.notes[$i] | [.slug, .description, .evidence, .body, .reason, .superseded_by]
            | map(. // "") | join("\n")' "$out" > "$run/check"
        if leaks "$run/check"; then
            printf '%s: it looks like it holds a secret or personal data\n' "$slug" >> "$run/refused"
            i=$((i + 1)) && continue
        fi
        file="$staging/$slug.md"
        if [ "$action" = archive ]; then
            if [ -f "$file" ]; then
                archive_note "$slug" "$(field "$i" .superseded_by)" "$why" || return 1
                printf '%s: %s\n' "$slug" "$why" >> "$run/archived"
            else
                printf '%s: archive of a note that isn'"'"'t there\n' "$slug" >> "$run/refused"
            fi
            i=$((i + 1)) && continue
        fi
        status="$(field "$i" .status)" evidence="$(field "$i" .evidence)"
        if [ "$status" = confirmed ]; then
            gone="$(missing_evidence "$evidence" | tr '\n' ' ' | sed 's/ $//')"
            if ! cites "$evidence"; then
                status=unverified
                printf '%s: its evidence cites no path:line or commit\n' "$slug" >> "$run/downgraded"
            elif [ -n "$gone" ]; then
                status=unverified evidence="$evidence (not found: $gone)"
                printf '%s: its evidence names %s, which the repository doesn'"'"'t have\n' "$slug" "$gone" >> "$run/downgraded"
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
        printf '%s: %s\n' "$slug" "$why" >> "$list"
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
        END { for (k in done) { split(k, p, FS); print p[1], p[2], done[k] } }' "$1" "$state/ledger.tsv" 2>/dev/null |
        LC_ALL=C sort > "$state/ledger.new" && mv "$state/ledger.new" "$state/ledger.tsv"
}

report() {
    r="$run/report.md"
    {
        printf '# Dream: %s, %s\n\n' "$(basename "$root")" "$ts"
        printf 'Model %s, cost $%s.\n' "$model" "$(jq -r '.total_cost_usd // "?"' "$run/response.json")"
        awk -F '\t' '{ printf "%s:%s, lines %s-%s\n", $1, $2, $4, $3 }' "$run/sessions.tsv" > "$run/read"
        list_section "Sessions read" "$run/read"
        list_section "Created" "$run/created"
        list_section "Updated" "$run/updated"
        list_section "Archived" "$run/archived"
        list_section "Kept as unverified: evidence not found" "$run/downgraded"
        list_section "Refused" "$run/refused"
        jq -r '.unverified_claims[]' "$out" > "$run/claims" && list_section "Claims not kept, or not verified" "$run/claims"
        jq -r '.conflicts[]' "$out" > "$run/conflicts" && list_section "Conflicts for the maintainer" "$run/conflicts"
        jq -r '.proposals[]' "$out" > "$run/proposals" && list_section "Proposals for the principles or decisions" "$run/proposals"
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
    --all) DREAM_NOTIFY=1 dream_all ;;
    -h | --help) sed -n '3,8p' "$0" | sed 's/^# \{0,1\}//' ;;
    -*) sed -n '3,8p' "$0" | sed 's/^# \{0,1\}//' >&2 && exit 2 ;;
    *) dream "${1:-.}" ;;
esac
