# <Project>

<What the project is and who it's for, in a sentence or two.>

## Read first

Read these before working here:

<!-- files to read -->

## Notes

<!-- The notes live in docs/. Where they're private, docs/ is a git-ignored repository of their own, and agent-workflow keeps this file and CLAUDE.md git-ignored too, so both may name what's in docs/. -->

The plans, decisions and reviews are in `docs/`. The current plan names the next step, so start there when you resume. Templates for a branch's spec, the decisions log and an edge list are in `docs/templates/`.

`docs/memory/` holds facts about the project that aren't rules or decisions, one note each, with `docs/memory/README.md` as their index. A note never overrides the rules, the decisions or the code, and an unverified one is a hint to check. `agent-workflow dream` keeps them up to date from finished sessions.

## Commit review

Commit review: on

<!-- on: the agent stops before each commit, amend, fixup and rebase for the maintainer's OK. off: it commits once the checks pass, and the maintainer reviews the branch at the push. Either way every push, every commit that touches a path in CODEOWNERS, and what agent-workflow dream leaves in docs/memory/ wait for an OK. Only the maintainer changes this line; without it, commit review is on. -->

## How to run and check it

<!-- Filled in by the agent the first time it checks its own work here, and kept up to date as the project changes; the maintainer approves it like any change. It lives here, not in one tool's skill, because every agent tool reads this file. Never write a line as a dash followed by a path in backticks: agent-workflow reads each such line as a file to read. -->

Run: <the command or steps that start the app, site, server or script>.

Check: <how to reach each screen or endpoint, and the tools for it, such as a browser or the simulator>. The proof goes in `build/proof/`.

Only the maintainer can check: <what the agent can't reach, and why, or "nothing">.

The features, in the maintainer's words:

| You say | It is | Where |
|---|---|---|
| <"the left sidebar"> | <the list of past chats> | <file or screen> |
