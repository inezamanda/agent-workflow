#!/bin/sh
# Tests core/dream: the transcript sources and dream.sh, with a fake claude that returns fixed JSON, so they never
# call a model, read the real ~/.claude or ~/.codex, or touch the real state.
# Usage: scripts/test-dream.sh (from anywhere in the repository)

root="$(git rev-parse --show-toplevel)" || exit 1
dream="$root/core/dream/dream.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/test-dream.XXXXXX")" || exit 1
work="$(cd "$work" && pwd -P)"
trap 'chmod -R u+w "$work" 2>/dev/null; rm -rf "$work"' EXIT
failures=0

check() { # check <name> <command...>
    name="$1"
    shift
    if "$@" >/dev/null 2>&1; then echo "ok    $name"; else echo "FAIL  $name"; failures=$((failures + 1)); fi
}
has() { grep -qF -- "$2" "$1"; }
lacks() { ! grep -qF -- "$2" "$1"; }

mkdir -p "$work/xdg" && : > "$work/gitconfig" || exit 1
export GIT_CONFIG_GLOBAL="$work/gitconfig" XDG_CONFIG_HOME="$work/xdg" GIT_CONFIG_NOSYSTEM=1
export CLAUDE_CONFIG_DIR="$work/claude" CODEX_HOME="$work/codex" DREAM_STATE="$work/state" \
    DREAM_REGISTRY="$work/registry" DREAM_IDLE_MINUTES=0 FAKE="$work/fake"
mkdir -p "$FAKE" "$work/bin" "$CLAUDE_CONFIG_DIR/projects/fixtures" || exit 1

# The fake claude counts its calls, keeps its arguments and prompt, and answers with $FAKE/out.json as Claude's
# structured output; FAKE_EXIT makes it fail, FAKE_RAW replaces the whole answer, FAKE_EDIT names a file it
# changes while it "thinks".
cat > "$work/bin/claude" <<'EOF'
#!/bin/sh
echo $(($(cat "$FAKE/calls" 2>/dev/null || echo 0) + 1)) > "$FAKE/calls"
printf '%s\n' "$@" > "$FAKE/args"
cat > "$FAKE/prompt"
[ -n "${FAKE_EDIT:-}" ] && echo "edited by hand" >> "$FAKE_EDIT"
[ "${FAKE_EXIT:-0}" = 0 ] || exit "$FAKE_EXIT"
[ -n "${FAKE_RAW:-}" ] && printf '%s' "$FAKE_RAW" && exit 0
jq -n --slurpfile o "$FAKE/out.json" '{is_error: false, total_cost_usd: 0.01, structured_output: $o[0]}'
EOF
# launchctl is faked too, so --enable never loads a job into the real launchd.
printf '#!/bin/sh\necho "$*" >> "$FAKE/launchctl"\n' > "$work/bin/launchctl"
chmod +x "$work/bin/claude" "$work/bin/launchctl"
export PATH="$work/bin:$PATH"
calls() { cat "$FAKE/calls" 2>/dev/null || echo 0; }
answer() { printf '%s' "$1" > "$FAKE/out.json"; }
empty='{"notes":[],"conflicts":[],"unverified_claims":[],"proposals":[]}'

project() { # project <name>: a repository with a tracked docs/ and one commit
    p="$work/$1"
    mkdir -p "$p/docs" && : > "$p/docs/.keep" && echo x > "$p/app.sh" && git -C "$p" init -q &&
        git -C "$p" add -A && git -C "$p" -c user.name=t -c user.email=t@t commit -qm init
}
commit_all() { git -C "$1" add -A && git -C "$1" -c user.name=t -c user.email=t@t commit -qm notes; }

# claude_session <id> <cwd> <text>: a Claude transcript with one of each kind of line the adapter must keep or drop.
claude_session() {
    jq -cn --arg cwd "$2" --arg t "$3" '
        {type: "user", cwd: $cwd, message: {content: $t}},
        {type: "assistant", cwd: $cwd, message: {content: [{type: "thinking", thinking: "SECRET-THOUGHT"}]}},
        {type: "assistant", cwd: $cwd, message: {content: [{type: "text", text: "done, migrated to sqlite"}]}},
        {type: "assistant", cwd: $cwd, message: {content: [{type: "tool_use", name: "Edit", input: {file_path: "src/db.sh"}}]}},
        {type: "user", cwd: $cwd, message: {content: [{type: "tool_result", content: "TOOL-OUTPUT"}]}},
        {type: "user", cwd: $cwd, isMeta: true, message: {content: "META-TEXT"}},
        {type: "assistant", cwd: $cwd, isSidechain: true, message: {content: [{type: "text", text: "SUBAGENT-TEXT"}]}},
        {type: "last-prompt", lastPrompt: "x"}' > "$CLAUDE_CONFIG_DIR/projects/fixtures/$1.jsonl"
}

# --- the sources

project a && project a-b && mkdir -p "$work/a/sub"
claude_session s1 "$work/a/sub" "we store notes in sqlite now"
claude_session s2 "$work/a-b" "project a-b only"
digest="$work/digest"
sh "$root/core/dream/sources/claude.sh" digest "$CLAUDE_CONFIG_DIR/projects/fixtures/s1.jsonl" 0 > "$digest"
check "claude: keeps user and assistant text" sh -c "grep -qx 'USER: we store notes in sqlite now' '$digest' && grep -qx 'ASSISTANT: done, migrated to sqlite' '$digest'"
check "claude: keeps a tool's name and file" has "$digest" "TOOL Edit: src/db.sh"
check "claude: drops thinking, tool output, meta and subagent lines" sh -c "! grep -qE 'SECRET-THOUGHT|TOOL-OUTPUT|META-TEXT|SUBAGENT-TEXT' '$digest'"
sh "$root/core/dream/sources/claude.sh" digest "$CLAUDE_CONFIG_DIR/projects/fixtures/s1.jsonl" 2 > "$digest"
check "claude: reads only the lines after the mark" sh -c "! grep -q 'USER: we store' '$digest' && grep -q 'ASSISTANT: done' '$digest'"
sh "$root/core/dream/sources/claude.sh" digest "$CLAUDE_CONFIG_DIR/projects/fixtures/s1.jsonl" 0 1 > "$digest"
check "claude: reads no further than the mark listed, so lines added since wait" sh -c "grep -q 'USER: we store' '$digest' && ! grep -q 'ASSISTANT: done' '$digest'"
check "mtime prints one integer" sh -c ". '$root/core/dream/sources/claude.sh' list /nowhere >/dev/null; mtime '$root/README.md' | grep -qxE '[0-9]+'"
sh "$root/core/dream/sources/claude.sh" list "$work/a" > "$work/list"
check "claude: lists s1 with its line count" sh -c "grep -q '^claude	s1	.*	8	' '$work/list'"
check "claude: never lists a sibling folder's session (a, not a-b)" lacks "$work/list" "s2"

mkdir -p "$CODEX_HOME/sessions/2026/12/01"
codex="$CODEX_HOME/sessions/2026/12/01/rollout-2026-12-01T10-00-00-abc.jsonl"
jq -cn --arg cwd "$work/a" '
    {type: "session_meta", payload: {id: "abc", cwd: $cwd}},
    {type: "response_item", payload: {type: "message", role: "developer", content: [{type: "input_text", text: "DEV-RULES"}]}},
    {type: "response_item", payload: {type: "message", role: "user", content: [{type: "input_text", text: "use pnpm here"}]}},
    {type: "response_item", payload: {type: "message", role: "assistant", content: [{type: "output_text", text: "switched to pnpm"}]}},
    {type: "event_msg", payload: {type: "task_complete"}}' > "$codex"
sh "$root/core/dream/sources/codex.sh" digest "$codex" 0 > "$digest"
check "codex: keeps user and assistant text" sh -c "grep -qx 'USER: use pnpm here' '$digest' && grep -qx 'ASSISTANT: switched to pnpm' '$digest'"
check "codex: drops developer messages" lacks "$digest" "DEV-RULES"
sh "$root/core/dream/sources/codex.sh" list "$work/a" > "$work/list"
check "codex: lists the project's session with its line count" sh -c "grep -q '^codex	2026-12-01T10-00-00-abc	.*	5	' '$work/list'"
if command -v zstd >/dev/null 2>&1; then
    zstd -q "$codex" -o "$codex.zst" && rm "$codex"
    sh "$root/core/dream/sources/codex.sh" list "$work/a" > "$work/list"
    check "codex: lists a compressed session" has "$work/list" "abc.jsonl.zst"
    zstd -dq "$codex.zst" -o "$codex" && rm "$codex.zst"
fi
rm "$codex"


echo
if [ "$failures" -eq 0 ]; then echo "all passed"; else echo "$failures failed"; exit 1; fi
