# Reference

The details behind the [README](../README.md): what a project gets, each guardrail, running memory and dreaming, special cases, and the repository layout.

## What a project gets

### `agent-workflow project`

**Instructions and docs**

- `AGENTS.md` at the root, which lists what an agent should read. Works with any agent tool.
- `CLAUDE.md` at the root, which imports `AGENTS.md` and the same files.
- `docs/principles.md`: how work is planned, proven, reviewed and committed.
- `CONTRIBUTING.md`: commits, branches and pull requests.
- `docs/templates/`: the spec, decisions log and edge list templates.
- `docs/memory/README.md`: the index of the project's [memory](dreaming.md), empty until the first dream.
- `.gitattributes`, which merges `docs/decisions.md` with `union` so the decisions log rarely conflicts.
- `/build/` in `.gitignore`, for scratch files and the agent's proof. A project that already commits files in `build/` keeps it as it is, and the run says so.

`AGENTS.md` also holds the project's commit review switch. With `Commit review: on`, the agent stops before each commit. With `off`, it commits on its own and you review the whole branch at the push. Pushes, and commits that touch a path in `CODEOWNERS`, wait for you either way. A project set up before the switch existed needs the current `core/principles.md` in its `docs/principles.md` before you turn it off, since the older one says to stop before each commit.

**Git hooks**

- `scripts/hooks/`: `commit-msg`, `pre-commit`, `post-checkout`, `checks.sh` and `scrub.sh`. If you keep an existing copy that differs from `core/hooks/`, it warns you.
- git is pointed at them, by setting `core.hooksPath`.

**CI and GitHub**

- `scripts/ci-checks.sh` and `.github/workflows/checks.yml`, which run the hooks again on every commit of a pull request. `checks.yml` is skipped if the project keeps older copies of the hooks, which would fail in CI; the script says which to replace.
- `.github/workflows/review.yml`: a Claude review of each pull request.
- `.github/pull_request_template.md`.
- `.github/CODEOWNERS` ([GitHub docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners)), used here as the list of protected paths. If the project already has one, it prints the lines to add instead.

**Claude Code**

- `.claude/settings.json` and `.claude/hooks/protected-edit.sh`, which ask before Claude edits a protected path or runs a command that can't be undone. If you keep an existing `settings.json`, it prints the block to add, or only the permission rules it lacks.
- `.claude/agents/code-reviewer.md`: a read-only reviewer for a whole branch.
- `.agents/skills/` for the project's own skills, with a `.claude/skills` link to it.

### `agent-workflow project --apple`

Everything above, plus:

- `CODING.md`, a Swift coding guide (a template), and `docs/code-smells.md`, a code-smell table for Swift.
- `.swift-format` and `.swiftlint.yml`, protected in `CODEOWNERS`.
- `scripts/hooks/pre-commit-swift`, which refuses a commit whose staged Swift files fail swift-format or SwiftLint, or are only partly staged. Core's `pre-commit` runs it.
- `.github/workflows/checks-swift.yml`, which runs the same lint and the packages listed in its `PACKAGES` on Linux. It's advisory: it doesn't block a merge.
- The swift-lsp plugin and the three Swift skills (see [Plugins](../README.md#plugins)).
- Three Instruments skills from [Axiom](https://github.com/CharlesWiltgen/Axiom) in `.agents/skills/`: `performance-profiling`, `memory-debugging` and `swiftui-performance`. Each comes with Axiom's MIT `LICENSE` and a `SOURCE.md` that says where it came from.
- Apple's Xcode plugin, for this project only. `.claude/settings.local.json` goes in `.gitignore`.

## Guardrails

The first four apply to every agent tool, since they check commits and pull requests. The last two are Claude Code's, and catch a mistake earlier.

| # | Where | What it checks |
|---|---|---|
| 1 | `pre-commit` hook | No commit on `main`. No word from the scrub list. A warning past 200 changed lines outside tests. If the notes are [private](#private-notes): no private path, and no line that points into them. |
| 2 | `commit-msg` hook | The message follows [Conventional Commits](https://www.conventionalcommits.org/), with types and scopes from `CONTRIBUTING.md` and a subject of at most 100 characters. No word from the scrub list, and no path into private notes. No AI attribution (such as a `Co-Authored-By: Claude` line) if `ALLOW_AI_CREDIT=0` in `commit-msg`. A `Protected: <why>` line when the commit changes a path in `CODEOWNERS`. |
| 3 | CI, `checks.yml` | Both hooks again on every commit of a pull request, using the base branch's copies, so a skipped hook is still caught. |
| 4 | GitHub ruleset | Set by hand on `main`: requires a pull request and the `checks` status, and blocks force pushes. `.github/CODEOWNERS` is the one list of protected paths. |
| 5 | Claude Code hook | Runs before Claude edits or writes a file (a `PreToolUse` hook), and asks you first if the path is protected. |
| 6 | Claude Code permissions | Rules in `.claude/settings.json`: refuse a merge or a force-push, and ask before any other push and before commands that lose work, such as `rm -rf`, `git reset --hard`, `git clean` or deleting a branch. They ask even in auto and bypass mode; `dontAsk` mode and `claude -p` refuse instead. |

These guard against mistakes, not against someone determined to get past them: the author holds the maintainer's credentials. `CONTRIBUTING.md` lists what they can't catch.

## Running dreaming

### Running it

```sh
agent-workflow dream --dry-run    # list the batches it would read
agent-workflow dream              # dream once, in this project
git diff docs/memory              # review; then commit, or undo:
git clean -fd docs/memory; git restore docs/memory
```

The next run won't start until you've committed or undone the last one. Where `docs/` is a repository of its own, run the git commands inside `docs/`. Where `docs/` is git-ignored and isn't a repository, there's no diff to review; the report names the backup that holds the memory from before the run.

Each batch's report, the ledger of sessions already read and the backups are in `~/.local/state/agent-workflow/dream/`, for the last 10 runs, every batch of each. A note you edit is yours from then on: dream leaves it as it is and puts the change it would have made in the report, under "Proposed changes to notes someone edited". To hand a note back, delete it, and dream writes it afresh when a session brings it up. The index marks such notes "(maintained by hand)", and dream's own commits have "agent-workflow dream" as their author, so `git log` shows which changes are yours. An undone run's sessions stay marked as read. To read everything still on disk again, delete the project's `ledger.tsv` there.

### The daily run

```sh
agent-workflow dream --enable     # this project joins the daily run
agent-workflow dream --disable
```

On macOS, `--enable` installs a launchd job, once, that runs `dream --all` daily at 13:00, and each project dreams every 2 days (`DREAM_EVERY_DAYS`), counted from its last model call, so a day the Mac sleeps through is caught up the next. If the Mac is asleep at 13:00, it runs when the Mac wakes. A manual `agent-workflow dream` doesn't wait. A run that's blocked or fails posts a notification. On Linux it prints a crontab line to add. Overlapping runs can't happen: each project has a lock.

Settings, all optional: `DREAM_MODEL` (default `sonnet`), `DREAM_BUDGET_USD` (2, for each batch), `DREAM_RUN_CAP` (200000 bytes of digest a batch), `DREAM_MAX_BATCHES` (2 a run, used only when there is that much to read; each batch is one model call), `DREAM_IDLE_MINUTES` (30), `DREAM_HOUR` (13), `DREAM_EVERY_DAYS` (2), `DREAM_AUTO_COMMIT` (1: commit each run's notes when `docs/` is its own repository).

### Supported agents

| Agent | Sessions | Tested |
|---|---|---|
| Claude Code | `~/.claude/projects/*/*.jsonl`, and the auto memory | fixtures pinned to 2.1.332's format; a live run |
| Codex | `~/.codex/sessions/**/rollout-*.jsonl[.zst]` (`.zst` needs `zstd`) | fixtures shaped like a real rollout; a live run |
| Cursor and others | not supported: no transcript file found | |

Both formats belong to their tools and may change with any release. The model call itself needs Claude Code, whichever agent wrote the sessions. It runs with `--safe-mode --restricted` and only Read, Grep and Glob, inside the project: no shell, no network, no MCP servers, no plugins.

### Limits

- Claude Code deletes transcripts after 30 days by default (`cleanupPeriodDays`), so a project not dreamed for that long loses them. A run warns when a session left waiting last changed 20 days ago or more.
- Verification is a model reading the code, and it can be wrong. Your review of the diff is the backstop.
- A forked or resumed session that copies its history into a new file is read twice; the second read should only confirm the same notes.
- Sessions are matched to a project by folder, so a repository at your home folder would take in every session under it.
- A session that fails every run, for example one that always hits the budget, is retried daily at that cost until you look at the reports.

## Special cases

### The project already has some of these files

`agent-workflow project` never overwrites a file. Instead:

- If the project has its own `AGENTS.md` or `CLAUDE.md`, it prints the files or import lines to add.
- If it has a `.claude/skills` folder, it prints the command that links it.
- If it was set up before the principles were renamed, they're at `docs/CLAUDE.md`. It doesn't add `docs/principles.md`; it prints the `git mv` to run and the lines to change.

### A `CLAUDE.md` in a parent folder (`--apple`)

Claude Code also loads `CLAUDE.md` files from folders above the project. So with `--apple`:

- If one of them already has the same text as `docs/code-smells.md`, the copy is left out.
- If one of them is a link to a clone's `apple/CLAUDE.md` that a move or rename broke, it says so and prints the `ln -sf` that fixes it. It doesn't add the copy then, since it would load twice once the link is fixed.

### Private notes

Your notes are private when `docs/` is git-ignored or is a repository of its own. Then:

- `AGENTS.md` and `CLAUDE.md` name private files, so they're added to `.gitignore`. If either is already tracked, it tells you how to untrack it.
- The `union` line goes in `docs/.gitattributes`, beside the decisions log, instead of the root `.gitattributes`.

**Worktrees:** git doesn't check out ignored files into a new worktree. So the `post-checkout` hook links `docs`, `AGENTS.md` and `CLAUDE.md` into the new worktree from the main one, each only when git ignores it. It links nothing in `.claude/`. It also adds `/docs` to `.git/info/exclude`, since the `/docs/` pattern doesn't match a link. If you make the notes public later, remove that line too.

`claude --worktree` doesn't run this hook: Claude Code checks its worktree out with `--no-checkout` and a reset, and git runs `post-checkout` for neither. For a session that has the notes, create the worktree with `git worktree add` and start `claude` inside it.

## Repository layout

Most of `core/` and `apple/` gets copied into projects. [What a project gets](#what-a-project-gets) lists each file and where it lands.

```
core/                    for any project
  global/                instructions for every session: AGENTS.md for any tool, CLAUDE.md for Claude Code
  project/               a project's root AGENTS.md and CLAUDE.md
  principles.md          how work is planned, proven, reviewed and committed
  CONTRIBUTING.md        commits, branches and pull requests (template)
  templates/             a branch's spec, a decisions log, an edge list and the memory index
  dream/                 agent-workflow dream: the script, its prompt and schema, one source per agent
  hooks/                 git hooks that check each commit and its message
  github/                CI checks, a Claude review of each pull request, a PR template, CODEOWNERS
  checks/                the script CI runs
  claude/                Claude Code's settings: a hook that asks before editing a protected path, and the permission rules
  agents/                a branch reviewer, and an experimental test writer (not copied)
  skills/                how a project keeps its own skills
  CLAUDE.md              forwards to global/CLAUDE.md, for older installs
apple/                   extras for Swift and SwiftUI apps, on top of core/
  CLAUDE.md, CODING.md   a Swift code-smell table and a coding guide (template)
  swift-format.json,     lint configs
  swiftlint.yml
  hooks/, github/        Swift lint on commit and in CI
  skills/                three Instruments skills from Axiom
install.sh               sets up a machine and a project
scripts/                 this repository's own hooks and tests
docs/                    this repository's own plan and decisions (not copied)
```

Templates have `<placeholders>` and `<!-- notes -->` to fill in or delete.
