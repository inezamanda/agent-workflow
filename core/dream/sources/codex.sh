#!/bin/sh
# Codex's sessions for one project, for agent-workflow dream. The rollout format is Codex's own and may change;
# scripts/test-dream.sh pins the parts read here. Compressed rollouts (.jsonl.zst) need zstd; without it they're
# skipped and named on stderr.
#
#   codex.sh list <path>...        one line per session whose cwd is one of the paths or inside one:
#                                  source, id, file, mark (lines so far), mtime (epoch seconds)
#   codex.sh digest <file> <from> <to>  the text of lines from+1 to to
#
# Only reads; never writes into ~/.codex.

base="${CODEX_HOME:-$HOME/.codex}/sessions"

# GNU stat first: on Linux, stat -f means the file system and prints a page before failing.
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1"; }

inside() {
    d="$1"
    shift
    for p in "$@"; do
        case "$d" in "$p" | "$p"/*) return 0 ;; esac
    done
    return 1
}

text() {
    case "$1" in
        *.zst) zstd -dcq "$1" ;;
        *) cat "$1" ;;
    esac
}

list() {
    zstd_missing=0
    for f in "$base"/*/*/*/rollout-*.jsonl "$base"/*/*/*/rollout-*.jsonl.zst; do
        [ -f "$f" ] || continue
        case "$f" in *.zst) command -v zstd >/dev/null 2>&1 || { zstd_missing=1 && continue; } ;; esac
        cwd="$(text "$f" 2>/dev/null | head -n 1 | jq -r 'select(.type == "session_meta") | .payload.cwd // empty' 2>/dev/null)"
        [ -n "$cwd" ] && inside "$cwd" "$@" || continue
        id="$(basename "$f")" && id="${id%.zst}" && id="${id%.jsonl}" && id="${id#rollout-}"
        printf 'codex\t%s\t%s\t%s\t%s\n' "$id" "$f" "$(text "$f" | wc -l | tr -d ' ')" "$(mtime "$f")"
    done
    [ "$zstd_missing" = 0 ] || echo "codex.sh: zstd isn't installed, so compressed Codex sessions were skipped" >&2
}

# User and assistant messages only: the developer messages are Codex's own instructions.
digest() {
    text "$1" | tail -n "+$(($2 + 1))" | head -n "$(($3 - $2))" | jq -rR '
        def cut: if length > 1500 then .[:1500] + " [...]" else . end;
        (try fromjson catch null) as $e
        | select($e != null and $e.type == "response_item" and $e.payload.type == "message"
                 and ($e.payload.role == "user" or $e.payload.role == "assistant"))
        | $e.payload.content[]? | select(.type == "input_text" or .type == "output_text")
        | "\($e.payload.role | ascii_upcase): \(.text | cut)"'
}

case "$1" in
    list) shift && list "$@" ;;
    digest) digest "$2" "${3:-0}" "${4:-999999999}" ;;
    *) echo "usage: codex.sh list <path>... | digest <file> <from> <to>" >&2 && exit 2 ;;
esac
