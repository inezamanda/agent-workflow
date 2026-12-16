@AGENTS.md

# Claude Code

These rules add to `AGENTS.md` for Claude Code: how to use its tools and the plugins installed with it (superpowers, caveman, ponytail and graphify). Where a plugin skill's defaults say otherwise, these rules win.

The goal is fewer rounds and less context read, not just shorter replies.

## Reading files

Use `offset` and `limit` to read only the part of a file you need. Don't re-read a whole file for a few lines.

## Which skill to use

If the project has its own workflow (see "Process" in the global `AGENTS.md`), follow it instead of superpowers' brainstorm, plan and execute chain. In the table, "No project workflow" covers projects without one.

Several plugins offer a skill for the same step. Use the one in the "Use" column. Run the others only when the user asks for them by name.

<!-- Why a table: skillOverrides in settings.json doesn't reach plugin skills, so it can't hide the extras. This table is what keeps them apart. -->

| Step | Use | Only if the user names it |
|---|---|---|
| Plan a branch | Plan mode: question the design with `grill-me`, then write the spec from `docs/templates/spec.md`. While planning, grill-me's rounds and recommended answers apply, an exception to principle 1; mid-branch questions follow principle 1. No project workflow: `superpowers:brainstorming`, then `superpowers:writing-plans` | `feature-dev`, `caveman:lean-build`, `grill-with-docs`, `wayfinder` |
| Build | In this session, from the approved plan. No project workflow: `superpowers:executing-plans` | `superpowers:subagent-driven-development`, `caveman:surgical-patch`, `caveman:safe-refactor` |
| Write tests first, for logic | `superpowers:test-driven-development` | `engineering:testing-strategy` |
| Fix a bug | `superpowers:systematic-debugging` | `caveman:investigate-first`, `engineering:debug` |
| Look something up | The Explore agent or `caveman:cavecrew-investigator` | `caveman:caveman-explore`, the general-purpose agent |
| Check work before saying it's done | `superpowers:verification-before-completion` | `caveman:verify-and-stop` |
| Review SwiftUI code | SwiftUI Pro (`swiftui-pro:swiftui-pro`) | Apple's `swiftui-specialist`, which is for writing SwiftUI, not reviewing it |
| Review a branch | The project's `code-reviewer` agent. No project workflow: `superpowers:requesting-code-review` | `ponytail:ponytail-review`, `caveman:caveman-review`, `caveman:cavecrew-reviewer`, `engineering:code-review`, `feature-dev:code-reviewer` |
| Finish a branch | "Guard-rails" in `AGENTS.md`: commit and push only with the user's OK | `superpowers:finishing-a-development-branch`, which offers to merge and push |

Ponytail stays on for every step. The `engineering` and `feature-dev` plugins aren't installed by this setup; their rows only matter where someone has added them.

## Size the process to the task

- **Small, clear change** (1-2 files, obvious intent): skip brainstorming and the plan file. Make the smallest change that works, and verify it once.
- **New feature or unclear request**: ask all your questions in one batch. Agree the plan before writing code, and don't reopen it mid-build. Review once at the end, not after each task.
- **Bug**: reproduce it and find the root cause before editing. Don't guess and retry.
- **Long work**: keep a short progress section in the plan or the project's notes, so the user can `/clear` and say "continue". Move finished history to a log, so resuming reads only what's left.

## Model

The model and effort are the user's settings: never change them yourself. When the work is light (docs, templates, small changes with tests), say so and suggest switching to the latest Sonnet with `/model`.

## Subagents

Keep each agent's default model; don't set one model for all of them.

- **Lookups** ("where is X", "what calls Y") that need a sweep across many files: use `caveman:cavecrew-investigator` or Explore, which both run on Haiku. Run a single grep or graphify query yourself. Never use the general-purpose agent for lookups: it runs on Opus.
- **Reviewers**: pass `effort: "high"` on the call. The project's `code-reviewer` template already sets it; the reviewer that `superpowers:requesting-code-review` starts doesn't.
- **A reviewer's prompt** holds only what the reviewer asks for (for the project's `code-reviewer`: which review, the spec's path, and in round 2 its round-1 findings), never the building session's reasoning. A reviewer told why the code is this way grades it the way the builder did.
- **Searches that read code**, not just find it (tracing a data flow, listing what breaks if X changes): you may pass `model: sonnet` on that call.

## graphify

Where `graphify-out/` exists, ask the graph before grepping. These run in Bash and cost no tokens:

- `graphify query "<question>"`
- `graphify explain "X"`
- `graphify affected "X"`

After code changes, `graphify update .` refreshes the graph, also for free. A full build costs tokens, so run one only when the user types `/graphify`. Don't suggest one for a small repo.

## Voice

Use caveman's terse voice for routine chat. `AGENTS.md` lists where plain English stays.

<!-- The block below is written by graphify's installer (graphify install --platform claude), which replaces it on every re-install. Keep it last, as its own "# graphify" heading, and don't edit it. -->
# graphify
- **graphify** (`~/.claude/skills/graphify/SKILL.md`) - any input to knowledge graph. Trigger: `/graphify`
When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else.
