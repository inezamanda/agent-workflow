# Spec: feat/dream-gaps

This branch closes the gaps that the comparison with Anthropic's memory and dreaming sources (9 Dec 2026) marked go:

- **Gap 3:** the Claude digest keeps failed commands.
- **Gap 4:** the report counts the sessions behind each note.
- **Gap 6:** the report warns when the index grows large.
- **Gap 5:** the dream proposes notes that hold beyond their project.

Each verdict, including the no-gos, is a 2026-12-09 Memory row in `docs/decisions.md`.

## Context

Facts checked on `main` (13c8691), 9 Dec 2026.

- The Claude digest reads one transcript line at a time and keeps only user text, assistant text and `tool_use` records. Tool results are dropped (`core/dream/sources/claude.sh:61-74`; the select is at `:65`, the tool_use branch at `:70-71`).
- In real transcripts a failed result is its own user line: a `tool_result` with `is_error: true` and string `content` (checked on the iOS app's largest session: 35 of 35 strings). In the iOS app's 71 sessions, 131 of 208 failed results start with `Exit code N`. The rest are harness errors: user rejections (37), permission denials, `<tool_use_error>`, "File does not exist".
- The xcodebuild and test-run failures show their cause at the end of the output, not the start.
- The Codex digest keeps no tool calls (`core/dream/sources/codex.sh:56-59`). It stays as it is, since Codex isn't in use.
- A note's `sources` are merged on update (`core/dream/dream.sh:577-584`). The report lists created and updated slugs with no counts (`dream.sh:620-654`).
- The index is written from frontmatter, one line per note, with no size check (`dream.sh:322-340`). The iOS app's index is 37 lines and 5.3 KB.
- Prompt step 6 is where proposals for rules and decisions are asked for (`core/dream/prompt.md:24`).
- The test fixture `claude_session` writes one line of each kind (`scripts/test-dream.sh:59-70`). The list test expects 8 lines (`:93`).
- `docs/dreaming.md:18` says "first 200 lines" of `MEMORY.md`. The docs say 200 lines or 25 KB.
- `docs/dreaming.md:44` names Claude Code 2.1.332. `autoDream` is still in 2.1.340 (the `autoDreamEnabled` setting key and `[autoDream]` log strings) and still undocumented.

Level: **full**, because it changes what the model reads from transcripts, which can hold secrets and personal data. Effort: **M**.

## Design review

| Decision | Chosen | Rejected, and why | Who |
|---|---|---|---|
| Which failed results | `is_error: true` whose text starts with `Exit code` | A list of harness phrases to block: it breaks when Claude Code rewords one. All errors: about a third are noise | maintainer, on the agent's recommendation |
| Which part | the `Exit code N` line + the last 300 characters, with `[...]` when cut | The first 300: xcodebuild's cause is at the end | maintainer, on the agent's recommendation |
| Where in the digest | its own `ERROR:` record, from the result's line, which follows its `TOOL Bash:` record | Joining by `tool_use_id`: state across lines for no gain | maintainer, on the agent's recommendation |
| Codex | unchanged | Codex isn't in use (2026-12-09 rows) | maintainer |
| Session count | `slug (n sessions)` in the report's Created and Updated lists, from the merged `sources` | In the index: loads every session, helps no agent | maintainer, on the agent's recommendation |
| Size warning | over 200 lines or over 25,600 bytes of index: a report section and one `warn` line; fixed numbers | A `DREAM_*` setting or a notification: nothing asks for them | maintainer, on the agent's recommendation |
| Cross-project | one line in prompt step 6: also list such a note in `proposals`, naming `apple/CODING.md`, the global rules or agent-workflow; the note stays | Shared memory: new machinery, privacy across projects | maintainer, on the agent's recommendation |
| Backlog | the iOS app's ledger is left alone; new sessions only | A re-read: about 19 paid batches | maintainer, on the agent's recommendation |
| Secrets in the report | the report's claims, conflicts and proposals go through `leaks()`; a match is withheld | Accept, as the report is local and `chmod 700`: it would contradict `dream.sh:515`, and the risk is new with this branch | maintainer (option 2), 9 Dec 2026 |
| Spec | new `docs/dream-gaps.md`; `docs/dreaming.md` gets only doc fixes | Appending to `dreaming.md`: it's a finished spec | maintainer, on the agent's recommendation |

## Edge list

Digest (`claude.sh digest`):

1. `is_error: true`, content matching `^Exit code -?[0-9]+`: kept as `ERROR: Exit code N` followed by the tail of the rest. The match is on the text, not on the first line, so output with no newline is still capped.
2. `is_error: true`, any other text (rejection, permission denial, `<tool_use_error>`, "File does not exist"): dropped.
3. `is_error` false or missing: dropped, as today, even when the text starts with `Exit code` (a success can print that too).
4. Content as an array of text blocks (not seen, but allowed by the format): its text joined, then the same rule.
5. Rest of the output 300 characters or less: kept whole, no `[...]`.
6. Longer rest: `[...]`, then its last 300 characters. The 1,500-character `cut` (`claude.sh:62`) is never applied to an `ERROR` record, so the tail is the real end of the output, not the end of its first 1,500 characters. jq slices by codepoint, so a multibyte character is never split.
7. A failed result on a sidechain (subagent) line: dropped, as today (`:65`).
8. An empty content after `Exit code N`: the exit line alone.
9. The record counts toward the 200 KB batch like any other record; a session still never splits mid-line.
10. Secrets in error text: tool output has never reached the dream before (`claude.sh:52-55`), and error tails are where environment dumps and tokens show up. Notes are still refused by the existing leak check (`dream.sh:205-223`). The report's `unverified_claims`, `conflicts` and `proposals` are written unscanned (`dream.sh:638-640`). Each item of those three lists that `leaks()` (`dream.sh:229`) matches is replaced with `[withheld: looked like a secret or personal data]`, as `dream.sh:515` already intends for the raw answer.
11. Several `tool_result` blocks on one line: one record, joined.

Report (`dream.sh report`):

12. A created note: its count is the number of distinct sessions in its `sources`. Creation doesn't de-duplicate today (`dream.sh:584`), so the count does.
13. An updated note: the same count over the merged `sources`, old and new.
14. `claude-memory:<file>` sources are auto memory files, not sessions (`dream.sh:190`), and aren't counted.
15. A note kept as `unverified` (downgraded): still listed with its count.
16. One session: "1 session", not "1 sessions". No session (only auto memory, or `sources` missing, since the schema doesn't require it): no count shown.
17. Archived and refused notes: no count.

Size warning:

18. It checks `$mem/README.md` after the swap (`dream.sh:603`), not the staging copy.
19. An index of exactly 200 lines and at most 25,600 bytes: no warning. 201 lines, or 25,601 bytes: warning.
20. The warning is a report section plus one `warn` line, which goes to stderr (`dream.sh:26`) and so to the schedule log. It repeats in every batch while memory stays large: twice in a run of 2 batches.
21. A batch with no model call (no new text): no report, so no warning.

Prompt:

22. The new line asks for a proposal *and* keeping the note. It changes no output field, so `schema.json` is unchanged.
23. The prompt is shared by every project, so it names places in general terms ("the project's coding guide, such as `apple/CODING.md` for an Apple project, the global rules, or agent-workflow"), not one platform's file alone.

## Tests

Mutations are run, since this is full level.

| Commit | Test | Mutation it catches |
|---|---|---|
| 1 | `claude: keeps a failed command's exit line and the end of its output` (the end marker is there, the head marker isn't, and no `cut` marker) | take the first 300 characters; keep the whole output; apply `cut` first |
| 1 | `claude: caps a failure with no newline` | match the exit line as the first line, keeping a one-line output whole |
| 1 | `claude: drops a successful result that starts with Exit code` | drop the `is_error` condition |
| 1 | `claude: drops harness errors and rejections` | drop the `Exit code` condition |
| 1 | `claude: keeps a short failure whole` (its exact record, `grep -qx`) | always add `[...]` |
| 1 | `report: withholds a claim, conflict or proposal that looks like a secret` | skip the scan for one of the three lists |
| 1 | `claude: the failure follows its TOOL Bash record` | — (pins the order the design relies on; fails if records are reordered) |
| 2 | `report: counts the sessions behind each created and updated note` | count only the new sources on update |
| 2 | `report: counts a repeated source once and no auto memory file` | count without de-duplicating; count `claude-memory:` |
| 2 | `report: says 1 session, not 1 sessions` | drop the singular |
| 2 | `report: warns when the index passes 200 lines` | drop the line check |
| 2 | `report: no warning at exactly 200 lines` | `-ge` instead of `-gt` |
| 2 | `report: warns when the index passes 25,600 bytes` | drop the byte check |
| 2 | `the prompt asks to propose notes that hold beyond the project` | delete the line (a guard against losing it, not a test of judgement) |

The failures get **their own fixture**, `claude_failures`, used only by the digest checks. `claude_session` runs in about 20 scenarios and its count is pinned at `test-dream.sh:93`, so it stays as it is. The new fixture holds:

- a `Bash` `tool_use`, followed by its failed result with long output (head and end markers);
- a one-line failure longer than 300 characters;
- a short failure;
- a failed harness error;
- a successful result whose text starts `Exit code 0`.

The size tests write the notes as files in a loop, commit them, and run with an empty answer; `write_index` lists them as "maintained by hand". The number of notes for exactly 200 lines comes from the template's line count plus the index's fixed lines, so a template edit doesn't break the test. The byte test uses fewer notes with long descriptions.

## Commits

1. `feat(dream): keep failed commands in the Claude digest`: `claude.sh` digest, the fixture and its tests, `leaks()` over the report's three lists, `claude.sh:52-55` and `docs/dreaming.md:82,186`. About 40 lines, S.
2. `feat(dream): count sessions per note, warn on a large index, propose notes beyond the project`: `dream.sh` report, `prompt.md` step 6, tests, and `docs/dreaming.md:18,44` (200 lines or 25 KB; autoDream in 2.1.340). About 40 lines, S.

## Proof

- `scripts/test-dream.sh`, `scripts/test-install.sh` and `scripts/test-hooks.sh` all pass. Each mutation above, applied alone, makes `test-dream.sh` fail.
- `agent-workflow dream --dry-run` on this repository shows batches, with no model call.
- The digest of a real iOS session, run by hand, shows `ERROR:` records for xcodebuild and SwiftLint failures and none for rejections. It's read locally and not committed, because it holds private names.
- Optional, about $0.04: one live run on a fixture project, with the report showing counts.

## Docs to update

- `docs/dreaming.md:18,44,82,186` (186: the adapters' test row says "without tool output")
- `core/dream/sources/claude.sh:52-55`: the header comment says tool output is left out
- `docs/decisions.md`: the 2026-12-09 rows are already written. The design-review rows above add nothing new beyond them, except the `Exit code` rule and the tail, which go in one more row.
- `README.md`, only if it describes the digest (check at commit 1).

## Ready for review

- [x] Every claim about existing code has a `path:line`.
- [x] Every test names its mutation, except the fixture count update.
- [x] Every decision names who made it, and none is still **not decided**.
- [x] The edge list is approved (maintainer, 9 Dec 2026, with the spec).
- [x] Every commit has a size.
- [x] The docs to update are listed.

Then a fresh spec reviewer (the project's `code-reviewer`, effort high) reads this before any code.

## Ledger

| # | Commit | Hash | Maintainer's notes |
|---|---|---|---|
| A | `docs: plan the dream gaps branch` | b03d924 | The spec and decisions in a commit of their own |
| T | `test(dream): make test-dream.sh pass on macOS` | d042b22 | Added mid-branch, maintainer's choice: 12 checks failed on macOS before this branch (bash 3.2 brace expansion, BSD `wc` padding) |
| 1 | `feat(dream): keep failed commands in the Claude digest` | 01a4d4f | With the report's leak check (spec review, option 2); a review fixup folded in |
| 2 | `feat(dream): count sessions per note, warn on a large index, propose notes beyond the project` | 164a1da | A review fixup folded in |
| F | `fix(dream): name a refused note by number when its slug looks like a secret` | 7bd3cc2 | From the branch review; the bug predates this branch |

Spec review: one round; round 2 skipped by the maintainer, since its musts were precision fixes.

### Branch review (10 Dec 2026)

No musts. Found by both the maintainer and the reviewer: none. Found only by the maintainer: none. Found only by the reviewer:

- A slug shaped like a token was printed raw in the report's refused list: fixed (F).
- Edge 16 had no test: added, folded into 2.
- The ledger was stale: this commit.
- A malformed `tool_result` array made jq fail. That drops a session only when it's the last line, since jq's exit status is the last input's: fixed with `.type?`, folded into 1.
- Rejected: `withheld()` cutting a list on a non-string item (the schema enforces strings), and tests for edges 11, 20, 21 and the byte boundary (low value).

Each commit passes `test-dream.sh` on its own; all mutations are caught.

Next: push and open the pull request, on the maintainer's OK.
