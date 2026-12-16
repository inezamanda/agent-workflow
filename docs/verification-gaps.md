# Verification gaps

A comparison of agent-workflow with the five rules of the video "SpaceX Engineer Explains: The New Rules of Building With AI" (Nate Herk, citing Lauren Tan, Boris Cherny and others), checked on `main` (ce6caee), 10 Dec 2026. The rules come from a third-party summary of the video and the maintainer's own notes from watching it, not a transcript.

The idea behind all five: building is now the cheap part, and most of the effort goes to checking. The work is to build checks that let the maintainer trust what an agent built without reading every line, and to turn each correction into one, so the review shrinks over time.

The maintainer went through the rules one at a time on 10 Dec; their notes are below, and the to-do list follows from them. Each item's decision goes in `docs/decisions.md` with the branch that builds it. A second pass, after this one, checks that `core/` holds nothing specific to the iOS app it was taken from, so a web project can use it as it is.

## What's already there

- Principle 4: "A claim is only as good as the run behind it." Bugs are reproduced before they're fixed.
- Every test in a spec names the mutation it catches (`core/templates/spec.md:29`).
- The spec has a free-text Proof section (`core/templates/spec.md:41`); the pull request template asks for screenshots, test counts and where it ran.
- The `code-reviewer` subagent starts without the builder's context and isn't told the maintainer's findings (`core/agents/code-reviewer.md:11`). The CI review (`core/github/review.yml`) checks each commit message's claims against the diff.
- Pushes and merges wait for the maintainer; `CODEOWNERS` paths are guarded by hooks, Claude's edit hook and CI from the base branch.
- "Adding a lesson" asks whether a tool can catch a mistake before writing a rule (`core/principles.md:19`).

## Maintainer's notes

- **Rule 1 (10 Dec):** tests passing isn't proof on its own, since a test can be written to match the code. Proof means the thing really working. A web project can show that in a browser; an iOS app in the simulator, with RocketSim for the camera and similar. Hardware no tool can reach may have to be checked by hand, and the Done when list should say so.
- **Rule 2 (10 Dec):** the agent does the hands-on check first, to cut manual steps and ship faster. The maintainer checks by hand only what the agent can't reach. This changes principle 5, which hands the build to the maintainer. The point is the hands-on QA passed to the agent, with a video or screenshots as the proof a person can see.
- **Rule 3 (10 Dec):** the grader stays Claude, a fresh one without the builder's context; Codex now and then, by hand, when there's time. No review for docs-only work: keep "Two levels" as it is.
- **Rule 4 (10 Dec):** reviewing every local commit is no longer needed for understanding: planning with grill-me already asks detail by detail (felt on Tepuk Nyamuk). Keep it as something a project can switch on or off. Dangerous commands get a real control, not only prose, and the template gets a general one-way door list for any project (backend included), which each project extends.
- **Rule 5 (10 Dec):** follow the rule: "can a tool catch it?" comes first in Adding a lesson. Comments: no full ban, but shape the comment rule so an agent can't use a comment as an excuse.


## To-do

Three branches, in this order: proof first, since the reviewer and the checks build on its Done when list. Revised after the review below.

### Branch A: proof (rules 1 to 3). Light: docs and templates only.

Done on `feat/proof`, 16 Dec 2026: f59a2a5 to a1a34c3 and the review record, not yet pushed. Its review is in `docs/proof.md`.

| # | Change | Files | Rule | Clashes with |
|---|---|---|---|---|
| A1 | A "Done when" section in the spec, replacing Proof. Each line is a result someone can check, the proof that shows it (a test, a screenshot or video, run output, a request's response), where that proof is kept, and who checks it: the agent, or the maintainer by hand where the agent can't reach. For work that isn't an app: a deck gets every slide shown, a script or automation one real run end to end. No tool names: they belong to the platform guide and the project. | `core/templates/spec.md` | 1, 2 | Nothing |
| A2 | A Ready for review line: every Done when line names its proof, where it's kept and who checks it. | `core/templates/spec.md` | 1 | Nothing |
| A3 | The agent uses what it built before saying it's done, the way a user would: a browser for the web, a request to a local server for a backend (its response kept), the platform's own tools elsewhere. It saves screenshots, video and output in the git-ignored `build/proof/`, shows them to the maintainer in chat, and lists them in Done when. The maintainer checks by hand only the lines marked for them. The pull request carries a short text summary; images only if the maintainer adds them, since they're public on a public repository. The template's "Screenshots or recording" and "Where it runs" fold into one "Done when" section. | `core/principles.md` (principle 5), `core/github/pull_request_template.md:21,37` | 2 | Principle 5, "give the maintainer a build to check": changed by the maintainer, 10 Dec |
| A3a | The Apple guide names the tools: the simulator, and RocketSim, which has a CLI and an agent skill for driving the simulator. The by-hand checklist says the agent does it first. | `apple/CODING.md:140` | 2 | Nothing |
| A4 | A "How to run and check it" section in each project's `AGENTS.md`: how to launch the app, how to reach each screen, the project's own tools, and the feature map (the features in the maintainer's words, such as "left sidebar = past chats"). The first hands-on check fills it in; later ones reuse it. A section, not a skill (review round 1). | `core/project/AGENTS.md` | 2 | Nothing |
| A5 | The session that starts the reviewer passes only what `code-reviewer.md:17,21` already asks for (which review, the spec's path, and in round 2 the round-1 findings), never its own reasoning. | `core/global/CLAUDE.md` (Subagents) | 3 | Nothing |
| A6 | The branch review checks the proof in `build/proof/` against the Done when list. | `core/agents/code-reviewer.md` | 3 | Nothing |

### Branch B: one-way doors (rule 4). Full: it changes the guardrails.

Done on `feat/one-way-doors`, 17 Dec 2026, not yet pushed. Its spec and reviews are in `docs/one-way-doors.md`, which wins where it differs from the table below.

| # | Change | Files | Rule | Clashes with |
|---|---|---|---|---|
| B1 | A one-way door rule with a general list, where a person approves each: deleted branches or tags and rewritten history; migrations that drop or rename, deletes, bulk production updates, deleted backups; deploys, store submits, published packages, release tags; email, SMS, push, posts and webhooks to people outside; payments, refunds, billing; making anything public, access changes, keys, a committed secret; deleted cloud resources and DNS; `rm -rf`, `git reset --hard`, `git clean`, `git checkout -- <file>`, `git stash drop`. Merges and force-pushes stay "never", as principle 1 says. Guarded paths stay in `CODEOWNERS`, the only list. Production stays out of the agent's reach: no deploy keys in a session, CI deploys after a merge. Each project adds its own doors in its adapted principles, in one place. | `core/principles.md` | 4 | Nothing: it widens principle 1's git list and keeps `CODEOWNERS` as the one list (decisions row 32) |
| B2 | The local commands in B1 get `ask` rules in Claude Code's `permissions`. They stop an agent's mistakes, not a deliberate bypass (`bash -c`, `git -C . push`), the same line as decisions row 36, and they get a decision row of their own, since row 33 chose a hook over static rules for edits. `install.sh` prints the ones missing for a project whose `settings.json` already exists, and never changes the file, with a test. | `core/claude/settings.json`, `install.sh`, `scripts/test-install.sh`, `docs/decisions.md` | 4 | Decisions row 33 (static rules), answered by a new row |
| B3 | A project switch in its `AGENTS.md`: "Commit review: on" (as now) or "off" (the agent commits once the checks pass, and the maintainer reviews at the push). A commit that touches a `CODEOWNERS` path always waits for the maintainer's OK, so they read every `Protected:` reason. Every push waits for their OK too. | `core/project/AGENTS.md`, `core/principles.md` (principles 6 and 9), `core/global/AGENTS.md` (Guard-rails), `core/global/CLAUDE.md` ("Finish a branch"), `core/agents/code-reviewer.md:3,11` | 4 | Principles 6 and 9, Guard-rails, the reviewer's "the maintainer reviewed each commit", decisions rows 31 and 65: changed by the maintainer, 10 Dec, each reworded for the "off" case |

### Branch C: corrections become checks (rule 5). Full: it adds hook logic.

| # | Change | Files | Rule | Clashes with |
|---|---|---|---|---|
| C1 | Adding a lesson asks "can a test, linter, formatter or hook catch it?" first, before "a principle already covers it". A check is built in the same branch or named in the next one's spec, not left listed under Checked by tools. This covers corrections in chat too. | `core/principles.md:16-22` | 5 | Our own step order: changed by the maintainer, 10 Dec |
| C2 | `dream` proposes a check before a rule or a note when it finds a repeated mistake. Proposals are free text, so the schema doesn't change. | `core/dream/prompt.md:24` | 5 | Nothing |
| C3 | The reviewer marks each finding a check could catch next time, and names the check. It also flags comments that excuse instead of explain, and each new `shortcut:` comment. | `core/agents/code-reviewer.md` | 5 | Nothing |
| C5 | Comments say why, never excuse: no comment about what the code doesn't do. A known limit goes in the decisions log or a ticket; a `shortcut:` comment must say when to fix it. The pre-commit hook blocks `TODO`, `FIXME`, `HACK` and `XXX` only right after a comment marker for the file's type (`//` for Swift and JS, `#` for shell and Python), on added lines; the fuzzier excuses ("for now", "workaround") are the reviewer's (C3). | `core/principles.md` (principle 10), `core/hooks/pre-commit`, `core/hooks/checks.sh`, `scripts/test-hooks.sh`, `core/global/CLAUDE.md` (ponytail) | 5 | Ponytail's `shortcut:` comments, a plugin default; the global `CLAUDE.md` already says its rules win |

### No-go

- A second model as a grader. Codex is used by hand now and then; the 2026-11-28 Tools row on other tools (`docs/decisions.md:10`) stands.
- A review for docs-only or light work. Two levels stays.
- Evidence files kept in the repository: they live in the git-ignored `build/proof/`.
- C4, a rule that corrections go to checks instead of Claude's auto memory: C1 covers corrections, and decisions row 73 relies on auto memory.

### After these

A pass over `core/` for anything specific to the iOS app it was taken from, so a web or backend project can use it as it is.

Projects set up before Branch A keep their old templates, since a copy that's there is never overwritten. In a later branch, `install.sh project` warns when a kept `docs/templates/` file differs from the clone's, with the existing `guard` helper; not for `docs/principles.md`, `AGENTS.md`, `code-reviewer.md` or the PR template, which projects fill in or adapt, so they would warn on every run. The iOS app's copies are brought up to date by hand, as a task in that repository (maintainer, 16 Dec).

## Review of this list

A fresh reviewer (Opus 5.5, high, given only this file) found five musts and eight shoulds on 10 Dec; the main claims were checked against the files. All are carried out above: B3's missed clashes and the `Protected:` hole, proof the reviewer couldn't reach, `install.sh` skipping an existing `settings.json`, the hook's false positives, the overstated `ask` rules, three copies of the door list, merges and force-pushes back to "never", A5's overlap, iOS tool names out of core, the template's overlapping sections, C4's overlap with C1.

Grill round 1 (10 Dec), all yes:

- A4 is a section in the project's `AGENTS.md`, steps and feature map together, not a skill: every agent tool reads it, and the feature map only helps if it's always loaded.
- Light work commits on its own (replaced by round 2's switch); every push still waits for the maintainer's OK.
- C5's hook blocks, on added comment lines only. A warning would be a line that can be skipped.
- Branches run A, then B, then C.

Grill round 2 (10 Dec), all yes:

- B3 is a per-project switch, not the branch level; a commit touching a `CODEOWNERS` path always waits for the maintainer.
- C5's hook is narrowed to `TODO`, `FIXME`, `HACK` and `XXX` after a comment marker; the rest goes to the reviewer.
- Proof lives in `build/proof/` and is shown in chat.
- `ask` rules are accepted as a guard against mistakes, with their own decision row.
- C4 is dropped.
- The mechanical fixes are applied.

Facts looked up on 10 Dec (code.claude.com permissions and permission-modes pages): an `ask` rule still prompts in bypass mode, and `deny` blocks in every mode; for auto mode the docs only imply it, through the order rules resolve in, so B2 checks it live. The preferred form is `Bash(git push *)`, which also matches a bare `git push` but not `git -C . push`. RocketSim has a CLI and an agent skill for driving the simulator; whether it can drive the simulator camera is still open, for A3a.
