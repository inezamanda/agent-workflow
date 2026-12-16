# Spec: feat/proof

Branch A of `docs/verification-gaps.md`: "done" means proven, and the agent proves it by using what it built, the way a user would. Today the spec's Proof section is free text nothing checks, principle 5 hands the build to the maintainer to try, and nothing records how to run and check a project. This branch makes each spec say up front what good looks like and how it's shown, has the agent do the hands-on check first and keep its evidence where the reviewer can read it, and gives the reviewer that check.

This spec is written to be carried out by a fresh session that hasn't seen the planning conversation. Everything it needs is here or in the files named.

## Handoff

- **Before the handoff:** on approval, the planning session saves this spec as `docs/proof.md` in the worktree, uncommitted, and does nothing else.
- **Where:** the worktree `.claude/worktrees/agent-workflow-verification-3b8198` in the main checkout. Its untracked `docs/verification-gaps.md` (the five-rule comparison, the maintainer's notes and the to-do list) and `docs/proof.md` (this spec) exist only there. Work in it; never in another checkout.
- **First:** rename the branch, local only: `git branch -m feat/proof` (approved by the maintainer, 10 Dec).
- **Each commit** (the maintainer's Guard-rails): run the tests below, then show `git diff --stat`, the proposed message and what to look at first, and wait for the maintainer's OK. One OK covers one commit. Messages are Conventional Commits, scopes as in `git log` (`install`, `templates`, `principles`, `apple`, `project`, `agents`), a body that says why, lines broken only between sentences.
- **Tests:** `sh scripts/test-install.sh` at every commit; at commit 2 and the last commit also `dash scripts/test-install.sh` (`/bin/dash` exists). `scripts/test-hooks.sh` and `scripts/test-dream.sh` aren't touched by this branch, but run both once before the branch review.
- **Never:** push, merge, edit `docs/decisions.md` rows already there (append only), or change files outside the list below.
- **Wording:** the texts below are the agreed content. Keep their meaning; small edits for flow are fine, and say what changed when asking for the OK. Write like principle 10: plain sentences, no colon chains.

## Context

Facts checked on `claude/agent-workflow-verification-3b8198` (ce6caee), 10 Dec 2026.

- The spec's Proof section is free text (`core/templates/spec.md:41-43`); its Ready for review list never mentions proof (`:49-58`).
- Principle 5 hands the build to the maintainer: "Give the maintainer a build to check" (`core/principles.md:70`). Scratch belongs in a git-ignored `build/` (`core/principles.md:120`); this repository's `.gitignore:1` is `build/`.
- The PR template has separate "Screenshots or recording" and "Where it runs" sections (`core/github/pull_request_template.md:21-23,37-39`).
- The Apple checklist asks "Have you used the screen by hand?" without saying who (`apple/CODING.md:140`).
- The project `AGENTS.md` template has no run or check section (`core/project/AGENTS.md:1-17`). `install.sh` fills its `<!-- files to read -->` marker (`install.sh:402`), and `scripts/test-install.sh:85` reads every line shaped ``- `path` `` as a file to read, checked at `:193`. A new section must not use that shape.
- The global rules' Subagents section says nothing about what a reviewer's prompt may hold (`core/global/CLAUDE.md:46-52`). The reviewer already expects only which review and the spec's path, plus round-1 findings in round 2 (`core/agents/code-reviewer.md:17,21`), may not open anything outside the repository (`:36`), and its Tests item doesn't look at proof (`:46`).
- `install.sh`'s `ignore <path> <why> [committed]` adds `/<path>` unless git already ignores it (`install.sh:217-236`). The project run calls it for `docs/` (`:393`, private notes only) and `.claude/settings.local.json` (`:454`, `--apple` only); nothing ignores `build/`. `scripts/test-install.sh:192` expects a project with public notes to have no `.gitignore`.
- The test's project cases: `p1` (`:174`) runs `project` twice (`:210-211`); `p9` (`:363`) starts with a `.gitignore` of `/docs/` without a newline; `fresh <name>` (`:77-82`) gives a case its own HOME.
- The iOS app's `.gitignore` already has `build/` (line 7). RocketSim has a CLI and an agent skill for driving the simulator (avanderlee.com, 10 Dec); whether it drives the simulator camera is unknown.
- `core/global/CLAUDE.md` is what `~/.claude/CLAUDE.md` links to in the main checkout, so commit 7 reaches every session only once merged to `main` there.
- `README.md` and `docs/reference.md` don't mention the Proof section; nothing to update there.

Level: **light**: docs and templates, plus one `install.sh` line with its tests. Effort: **M**.

## Design review

| Decision | Chosen | Rejected, and why | Who |
|---|---|---|---|
| Where "good" is defined | A Done when table in the spec, replacing Proof | A column on the edge list: edges are cases, not results. Only the PR template: too late, after the code | maintainer (grill, 10 Dec) |
| Done when's shape | Table: Result, Proof, Kept at, Checked by | Bullets: nothing forces the proof and who-checks parts | maintainer (grill, 10 Dec) |
| Who does the hands-on check | The agent first; the maintainer only the rows marked for them, with why | The maintainer tries every build: slow, and the agent has the tools | maintainer (10 Dec) |
| Where proof lives | Git-ignored `build/proof/`, shown in chat, listed in Done when | The PR: the reviewer can't open it and runs before it exists; public on a public repository. Tracked files: bloat | maintainer (grill round 2) |
| Recordings | Paired with screenshots of their key moments | Video alone: the reviewer reads images and text, not video | maintainer, on the agent's recommendation (10 Dec) |
| What `install.sh` ignores | `/build/`, in the committed `.gitignore`, every project | `/build/proof/` only: principle 8's scratch rule already uses `build/` | maintainer (grill, 10 Dec) |
| How to run and check a project | A section in the project's `AGENTS.md`, with the feature map as a table (You say, It is, Where) | A verify skill: only Claude sees it, and it must be remembered to load | maintainer (grill round 1) |
| Tool names | In `apple/CODING.md` and each project's `AGENTS.md` | In `core/`: iOS words in the general templates | maintainer (grill round 2) |
| Reviewer's prompt | The global rules say: only what the reviewer asks for, never the builder's reasoning | Rewriting the reviewer: it already says it | maintainer (grill round 2) |
| Proof the reviewer finds wanting | A missing or unconvincing row is a Should fix; one that hides a failure, a Must fix | Every gap a Must fix: blocks light branches on a screenshot | maintainer, on the agent's recommendation (10 Dec) |
| Reviews for this branch | No spec review; one branch review at the end, which also tries the new proof step on this branch | A spec review: the list was already reviewed fresh | maintainer (grill, 10 Dec) |

## Edge list

None as a separate file: docs and templates, plus one `install.sh` line. That line's edges are in Tests: no `.gitignore` yet, an existing `build/` line, a second run, a `.gitignore` without a final newline, notes in a repository of their own.

## Tests

All in `scripts/test-install.sh`. Commit 2's are written first and shown failing before the `install.sh` line exists.

| Commit | Test | Mutation it catches |
|---|---|---|
| 2 | `project with public notes ignores only /build/`, replacing `:192`: `[ "$(cat .gitignore)" = /build/ ]` in `p1` | The `ignore build/` call removed |
| 2 | `a second project run adds no second /build/`, after `:212`: `[ "$(grep -cx /build/ .gitignore)" -eq 1 ]` | `ignore`'s check skipped, so each run appends |
| 2 | `project keeps an existing build/ line and adds no /build/`: a new case beside `p9`, `printf 'build/\n' > .gitignore` before the run, then `[ "$(cat .gitignore)" = build/ ]` | The call without `committed`, or a plain append, adding `/build/` beside `build/` |
| 2 | Existing `p9` checks (`:363-373`) still pass, `/docs/` staying the whole first line | `/build/` written without the helper's newline guard |
| 6 | Existing `:193` (the three files to read) still passes | A ``- `path` `` line in the new section |

## Commits

Sizes count non-test lines added and removed.

### 1. `docs: plan the proof branch` (~150, S)

Add `docs/proof.md` (this spec) and `docs/verification-gaps.md`, and append these rows to `docs/decisions.md`'s first table:

| Date | Area | Decision | Why | Who |
| --- | --- | --- | --- | --- |
| 2026-12-10 | Process | The five rules of building with AI (`docs/verification-gaps.md`) become three branches, in order: A, proof; B, one-way doors; C, corrections become checks. | The reviewer and the checks build on A's Done when list. | maintainer |
| 2026-12-10 | Proof | A spec says what good looks like before any code, in a Done when table: the result, its proof, where it's kept and who checks it. It replaces the Proof section. Tests passing alone aren't proof. | A test can be written to match the code, and free text nobody checks proves nothing. | maintainer |
| 2026-12-10 | Proof | The agent does the hands-on check first, the way a user would; the maintainer checks only what it can't reach, such as hardware, and the row says why. Replaces principle 5's "give the maintainer a build to check". | Fewer manual steps. The agent has a browser, the simulator and RocketSim's CLI. | maintainer |
| 2026-12-10 | Proof | Proof lives in the git-ignored `build/proof/`, shown to the maintainer in chat and listed in Done when, not in the pull request. Every project run ignores `/build/`. | The reviewer can't open anything outside the repository and runs before a pull request exists; images on a public repository are public. | maintainer |
| 2026-12-10 | Agents | How to run and check a project, and its feature map in the maintainer's words, are a section of its `AGENTS.md`, not a verify skill. | Every agent tool reads `AGENTS.md`, and a feature map helps only if it's always loaded. | maintainer |
| 2026-12-10 | Review | A reviewer's prompt holds only what the reviewer asks for, never the building session's reasoning. | A reviewer told why the code is this way grades it the way the builder did. | maintainer |
| 2026-12-10 | Review | No second model as a grader for now; Codex by hand when there's time, and the 2026-11-28 Tools row on other tools stands. Docs-only and light work get no review unless asked. | Only a Claude subscription. Light stays cheap on purpose. | maintainer |
| 2026-12-10 | Process | Branch A is light: no spec review, one branch review at the end. | Its to-do list was already reviewed by a fresh reviewer. | maintainer |

(The table header is already in the file; append only the rows.)

### 2. `feat(install): ignore build/ in every project` (~3, S)

Write the tests above first and show them failing. Then in `install.sh`'s project run, right after the private-notes block ends (`install.sh:396`, before the comment at `:398`), add:

```sh
    # Scratch copies, worktrees and the agent's proof go in build/, which is never committed (principles 5 and 8).
    ignore build/ "for scratch files and the agent's proof" committed
```

Message body: why every project needs it (proof the reviewer reads, scratch per principle 8), and that an existing `build/` line is kept.

### 3. `docs(templates): replace Proof with a Done when table` (~20, S)

In `core/templates/spec.md`, replace `## Proof` and its line (`:41-43`) with:

```markdown
## Done when

<!-- What good looks like, decided before any code and approved with the spec. One row per result someone can check as a user would see it: "a saved note shows in the list", "GET /notes returns the new note", "every slide of the deck renders". Passing tests alone aren't proof, since a test can be written to match the code. Proof is the thing working: a screenshot or recording (with screenshots of its key moments, since a reviewer reads images, not video), a request and its response, a script's real run and its output, or a test for logic. Keep it in the git-ignored build/proof/, so the reviewer can read it. Checked by is the agent wherever it can reach; the maintainer only where it can't, such as hardware no tool drives, and the row says why. -->

| Result | Proof | Kept at | Checked by |
|---|---|---|---|
| <result> | <screenshot, recording, response, run output or test> | `build/proof/<file>` | <agent, or maintainer: why> |
```

And add to Ready for review, after the line on tests and mutations:

```markdown
- [ ] Every Done when row names its proof, where it's kept and who checks it; the maintainer only where the agent can't reach, with why.
```

### 4. `docs(principles): the agent checks its own work first` (~25, S)

In `core/principles.md`, principle 5, replace the bullet at `:70` with:

```markdown
- **The agent checks its own work first, the way a user would**, once the branch's last commit passes its tests. It runs the app, page, server or script, goes through each row of the spec's Done when, and keeps what it saw in `build/proof/`: screenshots, a recording with screenshots of its key moments, a response, the output. It shows these to the maintainer, with the rows it couldn't reach, which the maintainer checks by hand. The review runs meanwhile. The full suite comes last, at the push, after every finding is settled; a full run started earlier goes stale with the first fix.
```

In `core/github/pull_request_template.md`, replace `## Screenshots or recording` and its comment (`:21-23`) with the section below, and delete `## Where it runs` and its comment (`:37-39`):

```markdown
## Done when

<!-- The spec's Done when rows, each with what showed it: the agent's screenshot, recording, response or run output, or the maintainer's check by hand. Say what ran on a real device, browser or server, and what didn't. Add images only by hand: on a public repository they're public. Made-up data only, never a real person's. -->
```

### 5. `docs(apple): the agent uses the screen first` (~5, S)

In `apple/CODING.md`, replace item 7 (`:140`) with:

```markdown
7. Has the screen been used by hand? The agent does it first, in the simulator, driving it with RocketSim's CLI where it can, and keeps screenshots or a recording in `build/proof/`. The maintainer checks what it can't reach, such as the camera or a real device. Every keyboard, sheet, picker and alert can be closed, nothing overlaps when the keyboard is up, and everything that can be tapped looks tappable.
```

### 6. `docs(project): say how to run and check the project` (~20, S)

In `core/project/AGENTS.md`, after the Notes section, add:

```markdown
## How to run and check it

<!-- Filled in by the agent the first time it checks its own work here, and kept up to date as the project changes; the maintainer approves it like any change. It lives here, not in one tool's skill, because every agent tool reads this file. Never write a line as a dash followed by a path in backticks: agent-workflow reads those as files to read. -->

Run: <the command or steps that start the app, site, server or script>.

Check: <how to reach each screen or endpoint, and the tools for it, such as a browser or the simulator>. The proof goes in `build/proof/`.

Only the maintainer can check: <what the agent can't reach, and why, or "nothing">.

The features, in the maintainer's words:

| You say | It is | Where |
|---|---|---|
| <"the left sidebar"> | <the list of past chats> | <file or screen> |
```

### 7. `docs(agents): give reviewers no reasoning, and have them check the proof` (~6, S)

In `core/global/CLAUDE.md`, Subagents (`:46-52`), add after the Reviewers bullet:

```markdown
- **A reviewer's prompt** holds only what the reviewer asks for (for the project's `code-reviewer`: which review, the spec's path, and in round 2 its round-1 findings), never the building session's reasoning. A reviewer told why the code is this way grades it the way the builder did.
```

In `core/agents/code-reviewer.md`, append to item 7, Tests (`:46`):

```markdown
On a branch review, check the spec's Done when: each row has its proof in `build/proof/`, or names the maintainer's check and why, and the proof shows the result rather than only that something ran. A missing or unconvincing row is a Should fix; one that hides a failure, a Must fix.
```

### 8. `docs: record branch A's review` (~30, S)

After the branch review: in `docs/proof.md`, a Review section (the findings, each accepted or rejected with why, and the three lists from principle 6) and the Ledger filled; in `docs/verification-gaps.md`, Branch A marked done with its commits. Then stop: pushing waits for the maintainer's OK.

## Branch review

After commit 7, with the tests green: this repository has no `.claude/agents/code-reviewer.md`, so start a general-purpose Agent at `effort: "high"` whose prompt is `core/agents/code-reviewer.md` as committed (its placeholders filled: agent-workflow, reusable rules and templates installed into other projects; a mistake spreads to every project that installs it), followed by only: "Branch review. The spec is `docs/proof.md`. The branch is `feat/proof` against `main`." Nothing about the planning or why. Check each finding against the code before accepting it.

## Done when

| Result | Proof | Kept at | Checked by |
|---|---|---|---|
| `scripts/test-install.sh` passes under `sh` and `dash`, commit 2's new checks shown failing first | Run output before and after commit 2's `install.sh` line, and the final run | `build/proof/test-install.txt` | agent |
| A fresh project gets the Done when table, the run-and-check section with the same three files to read, and `/build/` in `.gitignore`; a second run changes nothing | In `build/proof/scratch/`: `git init`, then `HOME="$PWD/../home" <worktree>/install.sh project`, twice; the output of both runs, `cat .gitignore`, and `grep -n` of the new sections in `docs/templates/spec.md` and `AGENTS.md` | `build/proof/scratch-project.txt` | agent |
| The principles, the spec template, the PR template and the project `AGENTS.md` read well as a whole | A read-through of each changed file in full | none | maintainer: wording is judgement |
| The reviewer, given only the branch review line above, checks this table against `build/proof/` | Its report names each row | chat | maintainer: it's the reviewer's own output |
| `scripts/test-hooks.sh` and `scripts/test-dream.sh` still pass | Their output | `build/proof/other-tests.txt` | agent |

## Docs to update

`docs/decisions.md` (commit 1), `docs/verification-gaps.md` (commits 1 and 8), `docs/proof.md` (commits 1 and 8). Not `README.md` or `docs/reference.md`: neither names the Proof section.

## Ready for review

- [x] Every claim about existing code has a `path:line`, read at ce6caee.
- [x] Every test names the mutation it catches.
- [x] Every decision names who made it, and none is still **not decided**.
- [x] The edge list is covered in Tests (docs and one install line).
- [x] Every commit has a size, and none is over about 200 lines.
- [x] The docs to update are listed.
- [x] Every Done when row names its proof, where it's kept and who checks it.

## Review

One branch review, round 1, on 16 Dec 2026: a general-purpose agent at high effort, given `core/agents/code-reviewer.md` with its placeholders filled and the branch review line. Two lines were added to that prompt, neither with the building session's reasoning: the worktree's path, since the agent may start in the main checkout, and "read the rules if they aren't already in your context", since a general-purpose agent doesn't load this repository's `CLAUDE.md`. Each finding was checked against the code before it was accepted.

| # | Finding | Verdict | What was done |
|---|---|---|---|
| 1 | Must: `install.sh` ignores `build/` even where the project commits files in it (Go's `build/ci`, electron-builder), so new files there drop out of commits | Accepted | 7bd8b1b: the run skips the line when git tracks anything in `build/` and says why; test `p9e`; a decisions row narrows the 2026-12-10 one |
| 2 | Must: the PR template's Done when comment invites pasting run output, which holds local paths, into a pull request that's public on a public repository | Accepted | a1a34c3: one line per row naming the kind of proof and who checked it; the output stays in `build/proof/` |
| 3 | Should: `p9b` can't catch "the call without `committed`", because the helper's local check also sees `build/` in `.gitignore`; Done when row 1 overstated "shown failing first" | Accepted | 7bd8b1b: `p9c`, where only `.git/info/exclude` ignores `build/`; that mutation, run in `build/proof/review-fixes.txt`, fails it |
| 4 | Should: `p9` can't catch a `/build/` written without the newline guard, because the private-notes lines before it add the newline | Accepted | 7bd8b1b: `p9d`, a `.gitignore` of `dist` without a newline; a plain append, run in `build/proof/review-fixes.txt`, fails it |
| 5 | Should: a stray edit to `p9`'s line dropped a space | Accepted | 7bd8b1b: undone |
| 6 | Should: the comment cites principle 8, which is "Keep the sessions in step"; the scratch rule is in Rules: tools | Accepted | 7bd8b1b: the comment fixed. 2fc28cb's message and this spec's commit 2 text keep the old wording; rewording a commit needs the maintainer's OK |
| 7 | Should: `docs/reference.md` lists what a project gets but not the new `.gitignore` line | Accepted | 7bd8b1b: one bullet |
| 8 | Question: should the reviewer-prompt rule be in `core/global/AGENTS.md`, so tools other than Claude Code get it too? | Accepted by the maintainer | 8351f75: one sentence on the global `AGENTS.md`'s Review bullet, removed from `core/global/CLAUDE.md`, with a decisions row |
| 9 | Question: projects set up before this branch keep the old templates, since a copy that's there is never overwritten. Should the run say so? | Deferred by the maintainer | A later branch warns when a kept `docs/templates/` file differs, with `guard`; the iOS app is updated by hand. Recorded in `docs/verification-gaps.md`'s "After these" |

The three lists from principle 6:

- **Found by both:** none. The maintainer approved commits 1 to 3 as shown, then let the session commit the rest on its own, so there were no per-commit findings to compare.
- **Found only by the reviewer:** findings 1 to 9.
- **Found only by the building session, before the review:** the scrub hook refused commit 1 for an absolute path in the Handoff, made relative; commit 6's comment tripped the "no marker left" check with the words "files to read", reworded.

The Done when row on wording was the maintainer's; at their request the agent read the changed principles, spec template, PR template, project `AGENTS.md`, Apple checklist and reviewer item in full. It found one plain mistake, fixed in the commit after this review's record: the Apple checklist said "screenshots or a recording", where principle 5 and the spec template pair a recording with screenshots of its key moments. Nothing else changes meaning. The maintainer accepted this in place of their own read-through, and left 2fc28cb's message and this spec's commit 2 text citing principle 8 as they are.

Proof after the fixes: `build/proof/review-fixes.txt` (the new checks failing before the `install.sh` change, both mutations, then `sh` and `dash` passing). Round 2 wasn't run: this is a light branch, and each fix has its own test or mutation.

## Ledger

| # | Commit | Hash | Maintainer's notes |
|---|---|---|---|
| 1 | docs: plan the proof branch | f59a2a5 | OK; the Handoff's absolute path made relative after the scrub hook refused it |
| 2 | feat(install): ignore build/ in every project | 2fc28cb | OK |
| 3 | docs(templates): replace Proof with a Done when table | 6c7ea88 | OK |
| 4 | docs(principles): the agent checks its own work first | 753c025 | Committed by the session, under the maintainer's go for the rest of the branch |
| 5 | docs(apple): the agent uses the screen first | 8848477 | As 4 |
| 6 | docs(project): say how to run and check the project | 8462c33 | As 4; the comment reworded to pass the marker check |
| 7 | docs(agents): give reviewers no reasoning, and have them check the proof | 28eeddc | As 4 |
| 7a | fix(install): leave a tracked build/ alone | 7bd8b1b | Review findings 1 and 3 to 7 |
| 7b | docs(templates): keep proof output out of the pull request | a1a34c3 | Review finding 2 |
| 8 | docs: record branch A's review | 79fd225 | |
| 8a | docs(agents): put the reviewer-prompt rule where every tool reads it | 8351f75 | Review question 8, accepted |
| 8b | docs: settle the review's questions and fix the Apple checklist | this commit | The read-through, at the maintainer's request |

Next: push `feat/proof` and open the pull request; merging is the maintainer's.

Not in this branch: B (one-way doors), C (checks), the `core/` pass for iOS leftovers. Whether RocketSim drives the simulator camera is found out in the iOS app, not here.
