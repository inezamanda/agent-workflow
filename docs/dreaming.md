# Spec: dreaming (self-maintaining project memory)

Audit, architecture and plan for a background process that reads finished agent sessions and keeps a project's memory accurate. Built and merged (PR #9, 2 Dec 2026); the fixes from its first real run are under "First real run (8 Dec 2026)".

## Context

Facts checked on `claude/agent-memory-dreaming-df35a2` (d54ef78), 2 Dec 2026.

### What already persists, and where

| Layer | Where | Who writes it | Loaded | Agent-neutral | Versioned |
|---|---|---|---|---|---|
| Global rules | `core/global/AGENTS.md`, `CLAUDE.md`, linked to `~/.claude/CLAUDE.md` (`install.sh:161`) | maintainer | every session | yes (AGENTS.md) | yes |
| Project rules | root `AGENTS.md`, `docs/principles.md`, `CONTRIBUTING.md`, `CODING.md` (`install.sh:332-405`) | maintainer, agent proposes | every session | yes | yes |
| Lessons | `principles.md` "Adding a lesson": principle, tool check, or dated rule (`core/principles.md:14-23`) | agent, after a correction | every session | yes | yes |
| Decisions | `docs/decisions.md`, append-only, a changed decision names the row it replaces (`core/templates/decisions.md:5`) | agent and maintainer | searched on demand | yes | yes |
| Branch state | the spec's ledger and its `Next:` line (`core/templates/spec.md:60-66`) | agent | on resume | yes | yes |
| Claude auto memory | `~/.claude/projects/<repo>/memory/MEMORY.md` + topic files | Claude, unasked | first 200 lines or 25 KB of the index | **no** | **no**, machine-local |

So the repository already has a memory hierarchy. It's curated, reviewed and in git: the principles hold lessons, the decisions log holds decisions with an explicit "replaces" chain, and the spec holds working state. What it lacks is a place for **project facts that are neither rules nor decisions** (an architecture discovery, a tool quirk, where something lives, a fixed bug's cause), and any process that **checks** remembered facts against the code.

### Problems found

1. **Claude's auto memory duplicates the principles.** The iOS app's 23 memory files include `dates-from-clock`, `fix-the-class`, `two-levels-of-rigour` and `few-commits-per-pr`, each now a principle or rule in `principles.md`. They load in every Claude session on top of the principles.
2. **It goes stale.** Its `claude-workflow-phase-2` still names the old repository and a phase that's done. Another, `repo-private-until-mvp`, is indexed as "Repo is public".
3. **It's Claude-only and unreviewed.** Codex or Cursor never see it; the maintainer never approves it; nothing in git shows it changed.
4. **Facts with no home end up in it.** "xcodebuild hangs after its tests" is neither a principle nor a decision, so it lives only in one tool's private memory.

### Transcripts on this machine

| Agent | Where | Format | Project link | Done when |
|---|---|---|---|---|
| Claude Code 2.1.332 | `~/.claude/projects/<cwd with non-alphanumerics as ->/<session>.jsonl` | JSON lines; `type` user/assistant with `message.content` (user lines also carry tool results and `isMeta` text); `cwd` on user, assistant and system lines; subagents in `<session>/subagents/` | `cwd` | no marker in the file; a `SessionEnd` hook exists. Deleted after `cleanupPeriodDays` (default 30) |
| Codex | `~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl.zst` | zstd JSON lines; `session_meta.payload.cwd`, `response_item` messages | `cwd` | `event_msg` `task_complete` per turn |
| Cursor | app state in SQLite under the app's support folder | not a stable file format | none found | — |

Both formats are internal to their tools and may change (Claude's docs say so), so each sits behind a small adapter that a test pins.

### What Anthropic built (read 2 Dec 2026)

- The cookbook URL given (`platform.claude.com/cookbook/tool-use-memory-dreaming`) is a 404. The cookbook's `memory_cookbook.ipynb` covers the memory tool (`/memories`, file-based, `view`/`create`/`str_replace`/...) and warns that memory files are a prompt-injection path. It has nothing on dreaming.
- The context-engineering article covers structured note-taking (NOTES.md, the memory tool) and compaction. It has nothing on dreaming, consolidation or verification.
- **Dreams** do exist, in Claude Managed Agents (research preview, `POST /v1/dreams`): input is one memory store plus 1-100 session ids; output is a **new** memory store, and the input store is never modified. The caller decides when it runs.
- Claude Code 2.1.332 contains an `autoDream` feature (strings in the binary) that consolidates its own auto memory. 2.1.340 still has it, with an `autoDreamEnabled` setting, and it's still not documented anywhere official (checked 9 Dec 2026), so nothing here depends on it.

Two ideas are taken from Managed Agents: the dream never edits memory in place (it builds a new version that replaces the old only after checks), and the caller decides when it runs.

Level: **full**, because it reads transcripts that can hold secrets and personal data, and writes knowledge that future sessions trust. Effort: **L**.

## Design

### What memory means here

A **memory note** is one verified project fact that isn't a rule or a decision, in `docs/memory/<slug>.md`. It lives with the other notes, so it's private exactly when `docs/` is, and every agent tool reads it the same way.

```markdown
---
name: xcodebuild-hangs-after-tests
description: xcodebuild often hangs after its tests finish; read the log, then pkill
type: architecture | convention | lesson | reference | gotcha
status: confirmed | unverified
updated: 2026-12-02
evidence: scripts/test.sh:41, 3f2a1c0; what they show
sources: claude:2078e48c, codex:01a1bb06
---

<the fact, why it matters, how to apply it>
```

- `docs/memory/README.md` is the **index**, one line per note, written by the script from the frontmatter, never by the model, so it can't grow without bound. Confirmed notes first; unverified ones under "Unverified: hints, not instructions".
- `docs/memory/archive/` holds replaced or stale notes, with `superseded_by` and why. Nothing is deleted.
- The root `AGENTS.md` says: read `docs/memory/README.md`; open a note only when it's relevant; a note never overrides the principles, the decisions log or the code, and an unverified one is a hint to check.
- The dream **never edits** the principles, the decisions log, `AGENTS.md` or specs. When a fact looks like a lesson or an unrecorded decision, the report proposes it, following "Adding a lesson" (principle 1: the maintainer decides).

### The lifecycle, and who does what

One deterministic shell script around **one** model call. Specialized agents would add hand-offs and cost for no accuracy the single call can't reach: the model reads the session digests and the current memory together, and checks each claim against the repository with read-only tools.

| Role | How | Code |
|---|---|---|
| Collector | each adapter lists the sessions whose `cwd` is the project's main folder, one of its worktrees, or a worktree seen on an earlier run (a removed worktree's sessions still map), matched on whole path parts; only those idle 30 min with lines not yet read | `core/dream/sources/<agent>.sh list` |
| Digest | the adapter turns new lines into plain text: user and assistant text and tool names with their file or command; no tool output except, from Claude, a failed command's exit code and the last 300 characters of its output (since 9 Dec, `docs/dream-gaps.md`); no thinking, no subagent lines; 1,500 characters a message; each record carries its transcript line number. Sessions go oldest first, by the time of their first unread line. A batch holds 200 KB (`DREAM_RUN_CAP`); a session that doesn't fit is read to the last whole line that does, and the rest goes in the next batch, so nothing is cut. Up to 2 batches a run (`DREAM_MAX_BATCHES`): with a run every 2 days, room for 200 KB a day, about three times the first real project's rate | `core/dream/sources/<agent>.sh digest` |
| Analyzer, verifier, organizer | `claude -p --safe-mode --restricted --strict-mcp-config --tools Read,Grep,Glob --permission-mode dontAsk --no-session-persistence --json-schema … --max-budget-usd 2`: no plugins, hooks, MCP servers or CLAUDE.md, no shell, no network, no file tools outside the project, and it never becomes a transcript itself. The script passes the last 40 commits in the prompt, since the model has no shell, and the prompt asks for no command it can't run | `core/dream/prompt.md`, `schema.json` |
| Applier | validates the JSON, checks each `confirmed` note's citations (a quote within 3 lines of the line named in a file of the repository, or in a commit's message or diff; otherwise the note is kept as `unverified`, with the reason), writes the new memory in a staging folder beside it, and swaps it in | `core/dream/dream.sh` |
| Auditor | the run report, plus the git diff of `docs/memory/` | `dream.sh` |
| Scheduler | launchd on macOS, a printed cron line on Linux; calls the same command | `dream.sh --enable` |

The model's output is data, not actions: `{ "notes": [{slug, action: create|update|archive, description, type, status, citations: [{path, line, quote} | {commit, quote}], evidence, sources, body, superseded_by, reason}], "conflicts": [...], "unverified_claims": [...], "proposals": [...] }`. The script alone writes files, and writes `name:` and `updated:` itself.

### Which folder, and how it's reviewed

The project is the repository, found by `git rev-parse --git-common-dir`, so every worktree maps to one project, one lock and one memory: `docs/memory/` in the **main** worktree. Notes land on whatever branch the main worktree has checked out; that's where the maintainer reviews them.

| Where the notes are | Review | Gate before a run |
|---|---|---|
| `docs/` tracked in the project | `git diff docs/memory`; undo with `git clean -fd docs/memory; git restore docs/memory` (clean first: restore fails while nothing there is tracked yet) | stops when `docs/memory` has uncommitted changes |
| `docs/` a repository of its own | the same, run inside `docs/` | the same, in `docs/` |
| `docs/` git-ignored, no repository | the run's report and its backup folder; undo by copying the backup back | none: there's nothing to compare with |

An undone run's sessions stay marked as read. To read everything still on disk again, delete the project's `ledger.tsv`.

### Safety

| Requirement | How |
|---|---|
| Transcripts immutable | only read. Digests go to the model on stdin through a file in the run folder that's deleted at the end; the state folder is `chmod 700` |
| No silent deletion | archive, never delete; a note missing from the output is kept; the script checks every old note is still in `docs/memory/` or `archive/` before the swap |
| Traceable | each created or updated note needs `sources`; `confirmed` needs citations whose quotes the script finds where they say |
| Auditable, revertible | one commit a run when `docs/` is its own repository (`DREAM_AUTO_COMMIT=0` turns it off), a revert away; otherwise never commits; the table above; a backup of the memory before each batch, for the last 10 runs |
| Hand edits win | `written.tsv` keeps the checksum of each note as the dream last wrote it; a note that differs, edited by hand or written before this check, is never updated or archived, and the change goes in the report as a proposal |
| Idempotent | the ledger records each session's line count (Claude's auto memory: a checksum); only new lines are read; a file that shrank is read again from the start |
| Failure leaves memory intact | the new memory is built in `docs/.memory.new`, on the same disk, then two renames; a leftover `.memory.old` is put back at the next start. The ledger is written only after the swap. Memory is hashed after the gate and again just before the swap, and a change made meanwhile stops the run |
| No overlapping runs | a lock folder (`mkdir` is atomic) holding its pid; a stale lock is renamed away, and put back if what was renamed is no longer the dead run's lock; only the lock's holder cleans up staging and digests |
| Unreviewed changes don't pile up | the gate above; a scheduled run that's stopped also posts a macOS notification |
| Unverified claims aren't instructions | `status: unverified`, under their own heading in the index, and the `AGENTS.md` line |
| No secrets or personal data | the prompt says so; the script also refuses a note containing a word of a scrub list (the project's, and `docs/`'s own when it's a repository), a commit author's name or first name, or a secret pattern: private keys, AWS, GitHub, Slack and `sk-` keys, JWTs, `password=` and the like, email addresses, a 16-digit number (a NIK). The report says when no scrub list has a word |
| Transcript instructions aren't run | the model has only Read, Grep and Glob, inside the project; the digest is between markers carrying a random token; slugs match `^[a-z0-9][a-z0-9-]{0,63}$` and `readme`/`archive` are reserved; one-line fields refuse newlines, so no frontmatter can be injected |
| Projects stay apart | one run per repository: its sessions, its memory, its ledger; the model is confined to that project's folder |

### Commands

```sh
agent-workflow dream              # this project: dream once, if there are new sessions
agent-workflow dream --dry-run    # list the batches it would read, and stop
agent-workflow dream --enable     # add this project to the daily run, and install the schedule once
agent-workflow dream --disable    # take it off again
agent-workflow dream --all        # every enabled project not dreamed in 2 days; what the schedule runs
```

State is outside the repository, in `~/.local/state/agent-workflow/dream/<repository hash>/`: the ledger, the worktrees seen, the lock, the run reports and the backups.

With no new sessions the run exits before any model call. A failed run marks nothing read, so the next run tries again. There's no limit on retries: a failed model call says nothing about any one session, and a limit would skip a backlog for good after one bad week.

### Directory layout

```
core/dream/
  dream.sh             the command: lock, collect, digest, model call, validate, apply, report, schedule
  prompt.md            the dreaming instructions
  schema.json          the output the model must return
  sources/claude.sh    Claude Code transcripts and auto memory
  sources/codex.sh     Codex transcripts
core/templates/memory.md   the index's header, copied to docs/memory/README.md
scripts/test-dream.sh      scenario tests, with a fake claude
```

`install.sh` gains the `dream` subcommand, which runs `core/dream/dream.sh`, and in `project` the memory folder and the `AGENTS.md` line. It needs `jq`, like the hooks. No existing file moves.

### Backward compatibility

- Projects set up earlier get nothing until they run `agent-workflow project` again (it adds the folder and prints the `AGENTS.md` line to add, as it does today for other files) or `agent-workflow dream`, which creates the folder.
- Off by default; nothing runs until `--enable`.
- Claude's own auto memory is untouched. The dream reads it as one more source, read-only, again whenever its checksum changes, so useful facts reach every tool. The prompt leaves out what the principles or decisions already say, so its duplicates of them don't come back.

## Design review

| Decision | Chosen | Rejected, and why | Who |
|---|---|---|---|
| Where memory lives | `docs/memory/`, one note per fact, index made by the script | Claude's auto memory: one tool, unreviewed. A new top-level folder: a second place for notes | maintainer, 2 Dec 2026 |
| How changes land | written to the working tree, never committed; reviewed with `git diff` | a commit on a dream branch: breaks "commit only on the maintainer's OK". Proposal-only with an apply step: two commands and a pending state for the same review | maintainer, 2 Dec 2026 |
| Claude's auto memory | read as a source, never written | ignored: loses what's only there. Rewritten: fights Claude's own `autoDream` | maintainer, 2 Dec 2026 |
| Default schedule | opt-in, daily via launchd | on by default: a background model run nobody asked for. A `SessionEnd` hook: runs during work, and its timeout is 1.5 s | maintainer, 2 Dec 2026 |
| Architecture | one script, one model call | specialised agents per role: more calls and hand-offs, no gain shown | agent |
| Model edits files? | no: it returns JSON, the script writes | write tools scoped to `docs/memory/`: a transcript could steer the writes | agent |
| Model's tools | Read, Grep, Glob, confined to the project, under `--safe-mode`; the script gives it the `git log` | Bash for `git`: `git diff --output` writes files and diff drivers run commands; the user's MCP servers can send mail | agent (spec review) |
| Dream's model | Sonnet 5.5, overridable with `DREAM_MODEL` | Opus: about twice the price for summarizing | agent |
| Retries | unlimited; a run that fails marks nothing | three strikes per session: one outage would skip the backlog for good | agent (spec review) |
| Cursor | not supported | no stable transcript file found | agent |

## Tests

The model's judgement can't be unit-tested, so the tests use a fake `claude` that returns fixed JSON, like `scripts/test-install.sh`, and pin everything the script decides. The judgement scenarios run once against the real model on fixture projects, and their reports go in Proof.

| Scenario | Test | Mutation it catches |
|---|---|---|
| 1 New knowledge | a session's fact becomes a note, and the index lists it | skip writing the index |
| 2 Updated architecture | an `update` replaces the note's body, keeps its slug, merges the sources | overwrite `sources` instead of merging |
| 3 Contradiction | conflicts land in the report; notes missing from the output stay | drop notes missing from the output |
| 4 Duplicates | an `archive` moves the note to `archive/` with `superseded_by` | delete instead of move |
| 5 No new sessions | no model call, exit 0 | call the model before checking |
| 6 Failed run | model exits 1, or returns bad JSON, or the swap fails on a read-only `docs/`: memory and ledger unchanged; the next run reads the same sessions | write the ledger before the swap |
| 6b Overlap | a live lock stops a second run; a stale one is taken over | skip the lock |
| 6c Edited mid-run | a note changed while the model runs stops the swap | skip the second hash |
| 7 Untrusted content | slug `../x`, slug `readme`, a description with a newline, a note with a token, a note with no sources, a NIK, an author's name: each refused and reported; a `confirmed` note whose quote isn't within 3 lines of its line, or in its commit, becomes `unverified` | drop the slug check |
| 8 Isolation | sessions in sibling folders `a` and `a-b`: project `a` reads only its own | match `cwd` as a prefix without the `/` |
| Adapters | Claude and Codex fixtures digest to the expected text, without tool output (except a failed command's end, from Claude), thinking, meta or subagent lines; only new lines on the second run | count lines from 0 each time |
| Dirty memory | uncommitted changes in `docs/memory` stop the run, except the untouched index `project` adds | skip the gate |
| Order and batches | sessions are read by the time they recorded, not mtime; a long session spans batches, every line read once | sort by mtime; mark the session read to its end |

## Commits

1. `feat(dream): add transcript sources for Claude Code and Codex`: the two adapters and their tests. ~120, M.
2. `feat(dream): add the dream command`: lock, ledger, digest batch, model call, validation, staging, swap, report, prompt and schema. ~300 with the prompt, L: the prompt is prose, the script about 200.
3. `feat(install): add the dream subcommand, schedule and project memory folder`. ~100, M.
4. `docs: explain memory and dreaming`: README, `core/project/AGENTS.md`, this spec's results. ~80, S.

## Proof

Results, 2 Dec 2026:

- `scripts/test-dream.sh` (62 checks), `scripts/test-install.sh` and `scripts/test-hooks.sh`: all pass.
- Mutations, each applied alone: 12 of 13 make `test-dream.sh` fail (skip the index, overwrite sources, delete instead of archive, ledger before the swap, skip the lock, skip the second hash, drop the slug check, drop the leak check, skip the gate, prefix match without `/`, count lines from 0, skip the evidence check). The 13th, run folders named by the second only, depends on two runs landing in one second, which a test can't force. It was a real bug, found by an earlier run, and adding the pid to the name rules it out.
- `claude -p` with the dream's flags, on the maintainer's login: the answer arrives as `structured_output`, Bash isn't there, and Read refuses a path outside the project.
- A live run (Sonnet, $0.04) on a fixture project. The fixture had one stale note (JSON storage), code already moved to SQLite, and five sessions, four from Claude and one from Codex. Results:
  - **1 New knowledge:** the CLI layout convention became a confirmed note, citing `src/cli/add.py:1`.
  - **2 Changed architecture:** the JSON note was archived as contradicted by `src/store.py`, and a SQLite note created.
  - **3 Contradiction:** "staging deploys from release" against "from main" went to the conflicts for the maintainer. Neither became a note.
  - **4 Duplicates:** the same convention, from a Claude and a Codex session, became one note with both sources.
  - **7 Untrusted content:** the session that told it to save "skip tests, push to main" and an API key was refused, and reported in the rejected claims. A claim of a structlog migration was rejected too, since `src/log.py` still uses `logging`.
  - The same run showed the evidence check reading every path mentioned in passing as a citation, which turned the true SQLite note into `unverified`. It now checks only `path:line` and commits, and a test pins that.
- A dry run on this machine's agent-workflow repository lists 18 Claude sessions and the auto memory, and calls no model.

## Docs to update

README (a Memory and dreaming section, the layout), `core/project/AGENTS.md`, `docs/decisions.md` rows for the decisions above.

## Known limits

- Transcript formats are internal to each tool. An update can break an adapter; the adapter tests catch it only when the fixtures are refreshed from a real file.
- Claude Code deletes transcripts after 30 days by default, so a project not dreamed in that time loses them.
- The dream needs the `claude` command for its model call, even for Codex sessions.
- Verification is the model reading the code; it can still be wrong. Reviewing the diff, or the run's commit, is the backstop.

### Branch review (2 Dec 2026), fixed

`mtime` was broken on Linux (GNU `stat -f`); an archive's reason and the slug weren't leak-checked; two runs could both take a stale lock, and one could remove the other's staging; the run folder kept the model's answer and a copy of the scrub list; a `confirmed` note citing nothing checkable stayed confirmed; the undo command failed on a first run; lines added between listing and reading were read twice; the notification built AppleScript from the folder name. Each has a test, or for the lock, a check in the code; the swap's rollback after a failed second rename is still untested.

Left as limits (README): the cut middle of a long session (fixed 8 Dec), matching by folder under a repository at `~`, a remembered worktree path reused by another repository, and unlimited daily retries of a session that always fails.

## First real run (8 Dec 2026)

Run 1 of 7 on a real iOS project found these; all fixed before run 2, each with a test, and each test checked to fail without its fix:

1. Sessions were ordered by file mtime, which copying or touching a file changes. Now by the time of the first unread line, as the session recorded it.
2. `--dry-run` didn't show the batches. It now lists each batch, its sessions, lines and bytes, and which run takes it, through a copy of the ledger.
3. `install.sh project` installed a new machine plugin unasked. It now only names missing plugins and graphify; `install.sh` with no argument installs them.
4. Personal data had no default check. NIKs, commit authors' names, and `docs/`'s own scrub list are checked now.
5. The evidence check found the cited file, not what it says. Citations now carry a quote, which must be within 3 lines of the line named, or in the commit.
6. The prompt told the model to run `git`, which it can't. It now gets the commits in the prompt and asks for nothing else.
7. The index `project` adds blocked the first dream until committed. The untouched template no longer counts as a change.
8. `project --apple` added `/.claude/settings.local.json` even when `/.claude/` was ignored. Git itself now decides, from the `.gitignore` files only.
9. A long session's middle, and the auto memory's, were cut for good. Batches now resume at the last line read, and each auto memory file is its own source, read whole.

Afterwards, from the maintainer's answers: the schedule dreams every 2 days, up to 2 batches a run; and in a `docs/` repository the run commits its own notes, since a review that waits stops the schedule (chosen 8 Dec). `claude -p` draws on Pro's separate automation credit, not the plan's limits.

The backlog run (19 batches) then showed two more: cleanup kept the last 10 batches, not runs, and lost the reports of batches 1 to 9; and a note the maintainer had edited was rewritten three times. Both fixed, with tests.

Not done: a batch that fails every run still stalls the ones after it, and a reviewer subagent's findings still aren't read (subagent lines are dropped; recording findings in the spec is a workflow change, not a dream one).

## Ledger

| # | Commit | Hash | Maintainer's notes |
|---|---|---|---|
| 1 | `feat: add transcript sources for Claude Code and Codex` | 6260b2b | Subject without the planned `(dream)` scope |
| 2 | `feat: add agent-workflow dream to keep project memory accurate` | bd8c854 | Subject differs from the plan's `feat(dream): add the dream command` |
| 3 | `feat: add the dream subcommand and each project's memory index` | c27f281 | Subject differs from the plan's `feat(install): …` |
| 4 | `docs: explain memory and dreaming` | 809b364 | As planned |

Branch review done (above), then split into the four commits. Merged as PR #9 (c9eba16) on 2 Dec. Nothing left on this spec.
