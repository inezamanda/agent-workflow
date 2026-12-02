#!/bin/sh
# Claude Code's sessions for one project, for agent-workflow dream. The transcript format is Claude Code's own and
# may change with any release; scripts/test-dream.sh pins the parts read here.
#
#   claude.sh list <path>...       one line per session whose cwd is one of the paths or inside one:
#                                  source, id, file, mark (lines so far), mtime (epoch seconds)
#                                  plus one line for Claude's auto memory of the first path, when it has any:
#                                  its mark is a checksum, so it's read again only when it changes
#   claude.sh digest <file> <from> <to>  the text of lines from+1 to to, or the auto memory when <file> is its folder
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
    mem="$base/$(printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g')/memory"
    if [ -n "$(ls "$mem"/*.md 2>/dev/null)" ]; then
        sum="$(cat "$mem"/*.md | cksum | cut -d ' ' -f 1)"
        printf 'claude-memory\tauto-memory\t%s\t%s\t%s\n' "$mem" "$sum" "$(mtime "$mem")"
    fi
}

# Each message is cut to 1500 characters. Tool calls show only their name and the file or the start of the
# command, which is often what a claim like "migrated X" can be checked against; tool output and thinking are left
# out, since they're long and add little a check of the code doesn't.
digest() {
    if [ -d "$1" ]; then
        for m in "$1"/*.md; do printf '=== auto memory: %s\n' "$(basename "$m")" && cat "$m"; done
        return
    fi
    tail -n "+$(($2 + 1))" "$1" | head -n "$(($3 - $2))" | jq -rR '
        def cut: if length > 1500 then .[:1500] + " [...]" else . end;
        (try fromjson catch null) as $e
        | select($e != null and ($e.type == "user" or $e.type == "assistant") and ($e.isMeta | not) and ($e.isSidechain | not))
        | $e.message.content as $c
        | if ($c | type) == "string" then "\($e.type | ascii_upcase): \($c | cut)"
          else $c[] |
            if .type == "text" then "\($e.type | ascii_upcase): \(.text | cut)"
            elif .type == "tool_use" then
                "TOOL \(.name): \((.input.file_path // .input.path // .input.command // .input.pattern // "") | tostring | .[:160])"
            else empty end
          end'
}

case "$1" in
    list) shift && list "$@" ;;
    digest) digest "$2" "${3:-0}" "${4:-999999999}" ;;
    *) echo "usage: claude.sh list <path>... | digest <file> <from> <to>" >&2 && exit 2 ;;
esac
