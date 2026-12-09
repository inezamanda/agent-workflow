#!/bin/sh
# Claude Code's sessions for one project, for agent-workflow dream. The transcript format is Claude Code's own and
# may change with any release; scripts/test-dream.sh pins the parts read here.
#
#   claude.sh list <path>...       one line per session whose cwd is one of the paths or inside one:
#                                  source, id, file, mark (lines so far), mtime (epoch seconds)
#                                  plus one line per file of Claude's auto memory of the first path: its mark is a
#                                  checksum, so a file is read again only when it changes
#   claude.sh start <file> <from>  the time of the first line after from, as Claude wrote it (UTC, ISO 8601)
#   claude.sh digest <file> <from> <to>  lines from+1 to to, one JSON record [line number, text] per line that has
#                                  text, or one record [0, text] for an auto memory file
#
# Only reads; never writes into ~/.claude.

base="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"

# GNU stat first: on Linux, stat -f means the file system and prints a page before failing.
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1"; }

# inside <dir> <path>...: whether dir is one of the paths or under one. Whole path parts only, so /a/app never
# matches /a/app2.
inside() {
    d="$1"
    shift
    for p in "$@"; do
        case "$d" in "$p" | "$p"/*) return 0 ;; esac
    done
    return 1
}

list() {
    for f in "$base"/*/*.jsonl; do
        [ -f "$f" ] || continue
        # The first cwd is enough: a session keeps the folder it started in. grep stops at the first match, so a
        # long transcript isn't read whole.
        cwd="$(grep -m 1 -o '"cwd":"[^"]*"' "$f" | sed 's/^"cwd":"//; s/"$//')"
        [ -n "$cwd" ] && inside "$cwd" "$@" || continue
        printf 'claude\t%s\t%s\t%s\t%s\n' "$(basename "$f" .jsonl)" "$f" "$(wc -l < "$f" | tr -d ' ')" "$(mtime "$f")"
    done
    # Auto memory is keyed by the repository's main folder, with every character but letters and digits as -.
    # One line a file, so a change to one doesn't read them all again.
    mem="$base/$(printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g')/memory"
    for m in "$mem"/*.md; do
        [ -f "$m" ] || continue
        printf 'claude-memory\t%s\t%s\t%s\t%s\n' "$(basename "$m")" "$m" "$(cksum < "$m" | cut -d ' ' -f 1)" "$(mtime "$m")"
    done
}

# Each line carries its own time; the first one found after the mark dates what's left to read.
start() { tail -n "+$(($2 + 1))" "$1" | grep -m 1 -o '"timestamp":"[^"]*"' | cut -d '"' -f 4; }

# Each message is cut to 1500 characters. Tool calls show only their name and the file or the start of the
# command, which is often what a claim like "migrated X" can be checked against; thinking and tool output are left
# out, since they're long and add little a check of the code doesn't. The exception is a command that failed: its
# exit code and the last 300 characters of its output, where xcodebuild and test runs print the cause, so a
# failure that recurs across sessions can be seen even when nobody mentions it. Only results that start with
# "Exit code" count, which leaves out the harness's own errors (rejections, denials, files not read yet). Each
# record carries its line number, so dream.sh can stop between two lines and read the rest in its next batch, and
# nothing is cut.
digest() {
    if [ "$(basename "$(dirname "$1")")" = memory ] && [ "${1##*.}" = md ]; then
        jq -cRs --arg name "$(basename "$1")" '[0, "=== auto memory: \($name)\n\(.)"]' "$1"
        return
    fi
    tail -n "+$(($2 + 1))" "$1" | head -n "$(($3 - $2))" | awk -v from="$2" '{ printf "%d\t%s\n", NR + from, $0 }' | jq -cR '
        def cut: if length > 1500 then .[:1500] + " [...]" else . end;
        index("\t") as $t | (.[:$t] | tonumber) as $n
        | (.[$t + 1:] | try fromjson catch null) as $e
        | select($e != null and ($e.type == "user" or $e.type == "assistant") and ($e.isMeta | not) and ($e.isSidechain | not))
        | $e.message.content as $c
        | [if ($c | type) == "string" then "\($e.type | ascii_upcase): \($c | cut)"
          else $c[] |
            if .type == "text" then "\($e.type | ascii_upcase): \(.text | cut)"
            elif .type == "tool_use" then
                "TOOL \(.name): \((.input.file_path // .input.path // .input.command // .input.pattern // "") | tostring | .[:160])"
            elif .type == "tool_result" and .is_error == true then
                (.content | if type == "string" then . elif type == "array" then map(select(.type? == "text") | .text) | join("\n") else "" end
                 | capture("^(?<exit>Exit code -?[0-9]+)(?<rest>[\\s\\S]*)")) as $m
                | ($m.rest | sub("^\\s+"; "")) as $r
                | "ERROR: \($m.exit)" + if $r == "" then "" elif ($r | length) <= 300 then "\n" + $r else "\n[...] " + $r[-300:] end
            else empty end
          end]
        | select(length > 0) | [$n, join("\n")]'
}

case "$1" in
    list) shift && list "$@" ;;
    start) start "$2" "${3:-0}" ;;
    digest) digest "$2" "${3:-0}" "${4:-999999999}" ;;
    *) echo "usage: claude.sh list <path>... | start <file> <from> | digest <file> <from> <to>" >&2 && exit 2 ;;
esac
