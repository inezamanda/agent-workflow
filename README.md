# agent-workflow

My setup for working with [Claude Code](https://claude.com/claude-code) and other coding agents. The agent writes the code. I make the decisions, review every commit before it goes in, and make sure I understand each step.

It gives you:

- **Instructions for the agent**: how to plan, prove, review and commit work, for every session and every project.
- **Guardrails**: git hooks, CI checks and a Claude Code hook that catch common mistakes, such as committing to `main` or editing a protected file.
- **Templates**: a spec, a decisions log and an edge list for each branch, plus a contributing guide and a pull request template.
- **Plugins and skills**: a curated set for Claude Code, with extras for Swift and SwiftUI apps.
- **Memory**: project facts in `docs/memory/`, kept accurate from finished sessions by `agent-workflow dream` (experimental).

It's tuned for apps on Apple platforms, but most of it works for any project. I didn't write it for others to use, but you're welcome to borrow from it.

## Contents

- [Key terms](#key-terms)
- [Quick start](#quick-start)
- [What a project gets](#what-a-project-gets)
- [Guardrails](#guardrails)
- [Plugins](#plugins)
- [Memory and dreaming](#memory-and-dreaming)
- [Updating](#updating)
- [Special cases](#special-cases)
- [Repository layout](#repository-layout)
- [Working on this repository](#working-on-this-repository)

## Key terms

- **Scrub list**: words that must never end up in the repository, such as real names. The hooks refuse any commit that contains one.
- **Spec, edge list, decisions log**: the planning files for a branch. The spec says what the branch does and how it's tested. The edge list covers the unusual cases (empty input, wrong input, and so on). The decisions log records each choice and why.

## Quick start

### 1. Set up your machine (once, on a Mac or a Linux VM)

```sh
git clone https://github.com/inezamanda/agent-workflow.git ~/.agent-workflow
~/.agent-workflow/install.sh
```

Or, without cloning first (this clones to `~/.agent-workflow` for you):

```sh
curl -fsSL https://raw.githubusercontent.com/inezamanda/agent-workflow/main/install.sh | sh
```

Piping a script into `sh` runs it without showing it to you. Read [`install.sh`](install.sh) first if you haven't.

The script:

- links `~/.claude/CLAUDE.md` to `core/global/CLAUDE.md`, which imports `AGENTS.md` beside it. An existing `~/.claude/CLAUDE.md` is moved to a dated backup first.
- adds an `agent-workflow` command in `~/.local/bin`.
- installs the [plugins](#plugins), if Claude Code is installed.

Each step is skipped if it's already done, so it's safe to run again.

Claude Code loads `~/.claude/CLAUDE.md` in every project. A project's own `CLAUDE.md` wins where the two differ.

### 2. Set up a project

At the root of the project's repository:

```sh
agent-workflow project             # any project
agent-workflow project --apple     # a Swift or SwiftUI app
```

It never overwrites a file that's already there. See [What a project gets](#what-a-project-gets) for the full list.

### 3. Finish by hand

1. Create the scrub list, or every commit is refused: write the words to keep out of the repository in `.git/info/scrub-words`, one per line. It lives inside `.git`, so it's never committed.
2. Fill in the `<placeholders>` in the copied files, and fill in or delete the `<!-- notes -->`.
3. Add a `CLAUDE_CODE_OAUTH_TOKEN` secret to the GitHub repository, for `review.yml`. Make the token with `claude setup-token`.
4. Protect `main` with a GitHub ruleset (Settings, Rules, Rulesets): require a pull request, require the `checks` status, and block force pushes.
5. In each plan, pick a level from `principles.md`:
   - **full**, for projects that hold people's data, money or credentials;
   - **light**, for everything else.

### Using another agent tool

A project's `AGENTS.md`, the principles and the project's skills work with any agent tool that reads `AGENTS.md` and `.agents/skills/`, such as Codex, Cursor or OpenCode. The git hooks and CI apply whatever tool you use. The reviewer agent and the edit hook are Claude Code only for now; another tool gets its own small files once it's really used.

Without the plugins, the principles and templates still work: delete the plugin parts of `core/global/CLAUDE.md` ("Which skill to use", "graphify" and "Voice").

## What a project gets

### `agent-workflow project`

**Instructions and docs**

- `AGENTS.md` at the root, which lists what an agent should read. Works with any agent tool.
- `CLAUDE.md` at the root, which imports `AGENTS.md` and the same files.
- `docs/principles.md`: how work is planned, proven, reviewed and committed.
- `CONTRIBUTING.md`: commits, branches and pull requests.
- `docs/templates/`: the spec, decisions log and edge list templates.
- `docs/memory/README.md`: the index of the project's [memory](#memory-and-dreaming), empty until the first dream.
- `.gitattributes`, which merges `docs/decisions.md` with `union` so the decisions log rarely conflicts.

**Git hooks**

- `scripts/hooks/`: `commit-msg`, `pre-commit`, `post-checkout`, `checks.sh` and `scrub.sh`. If you keep an existing copy that differs from `core/hooks/`, it warns you.
- git is pointed at them, by setting `core.hooksPath`.

**CI and GitHub**

- `scripts/ci-checks.sh` and `.github/workflows/checks.yml`, which run the hooks again on every commit of a pull request. `checks.yml` is skipped if the project keeps older copies of the hooks, which would fail in CI; the script says which to replace.
- `.github/workflows/review.yml`: a Claude review of each pull request.
- `.github/pull_request_template.md`.
- `.github/CODEOWNERS` ([GitHub docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners)), used here as the list of protected paths. If the project already has one, it prints the lines to add instead.

**Claude Code**

- `.claude/settings.json` and `.claude/hooks/protected-edit.sh`, which ask before Claude edits a protected path. If you keep an existing `settings.json`, it prints the block to add.
- `.claude/agents/code-reviewer.md`: a read-only reviewer for a whole branch.
- `.agents/skills/` for the project's own skills, with a `.claude/skills` link to it.

### `agent-workflow project --apple`

Everything above, plus:

- `CODING.md`, a Swift coding guide (a template), and `docs/code-smells.md`, a code-smell table for Swift.
- `.swift-format` and `.swiftlint.yml`, protected in `CODEOWNERS`.
- `scripts/hooks/pre-commit-swift`, which refuses a commit whose staged Swift files fail swift-format or SwiftLint, or are only partly staged. Core's `pre-commit` runs it.
- `.github/workflows/checks-swift.yml`, which runs the same lint and the packages listed in its `PACKAGES` on Linux. It's advisory: it doesn't block a merge.
- The swift-lsp plugin and the three Swift skills (see [Plugins](#plugins)).
- Three Instruments skills from [Axiom](https://github.com/CharlesWiltgen/Axiom) in `.agents/skills/`: `performance-profiling`, `memory-debugging` and `swiftui-performance`. Each comes with Axiom's MIT `LICENSE` and a `SOURCE.md` that says where it came from.
- Apple's Xcode plugin, for this project only. `.claude/settings.local.json` goes in `.gitignore`.

## Guardrails

The first four apply to every agent tool, since they check commits and pull requests. The fifth is Claude Code's, and catches a mistake earlier.

| # | Where | What it checks |
|---|---|---|
| 1 | `pre-commit` hook | No commit on `main`. No word from the scrub list. A warning past 200 changed lines outside tests. If the notes are [private](#private-notes): no private path, and no line that points into them. |
| 2 | `commit-msg` hook | The message follows [Conventional Commits](https://www.conventionalcommits.org/), with types and scopes from `CONTRIBUTING.md` and a subject of at most 100 characters. No word from the scrub list, and no path into private notes. No AI attribution (such as a `Co-Authored-By: Claude` line) if `ALLOW_AI_CREDIT=0` in `commit-msg`. A `Protected: <why>` line when the commit changes a path in `CODEOWNERS`. |
| 3 | CI, `checks.yml` | Both hooks again on every commit of a pull request, using the base branch's copies, so a skipped hook is still caught. |
| 4 | GitHub ruleset | Set by hand on `main`: requires a pull request and the `checks` status, and blocks force pushes. `.github/CODEOWNERS` is the one list of protected paths. |
| 5 | Claude Code hook | Runs before Claude edits or writes a file (a `PreToolUse` hook), and asks you first if the path is protected. |

These guard against mistakes, not against someone determined to get past them: the author holds the maintainer's credentials. `CONTRIBUTING.md` lists what they can't catch.

## Plugins

`core/global/CLAUDE.md` sets how these work together. Each is someone else's project.

### For every project

- [superpowers](https://github.com/obra/superpowers): skills for brainstorming, planning, debugging and verifying.
- [mattpocock-skills](https://github.com/mattpocock/skills): its `grill-me` skill questions a design in rounds while planning a branch; the spec template stays the written plan.
- [caveman](https://github.com/JuliusBrussee/caveman): terse replies in routine chat.
- [ponytail](https://github.com/DietrichGebert/ponytail): the smallest change that solves the task.
- [graphify](https://github.com/Graphify-Labs/graphify): a code graph to query before searching files. Needs [uv](https://docs.astral.sh/uv/); without it, the script skips graphify and says so.

### With `--apple` only

- **Apple's Xcode plugin** (`xcode@claude-plugins-official`): Apple's skills for SwiftUI, accessibility and App Intents, and Xcode's tools (build, test, previews, documentation search) through `xcrun mcpbridge`.
  - Installed at local scope (`.claude/settings.local.json`), so it applies to that project and its linked worktrees only.
  - Needs Xcode 27 or later; without it, the script skips the plugin and says so.
  - Claude Code installs it by running `xcrun agent plugin path --plugin-format claude`, and the script accepts only that command. If the marketplace ever shows a different one, the script prints it and installs nothing.
  - Its skills add about 4k tokens to every session in that project.
  - The first time an agent opens or creates a project through Xcode's tools, Xcode asks you to approve it.
- **SwiftLint** (`brew install swiftlint`) and **swift-format** (comes with Xcode). `pre-commit-swift` refuses every Swift commit while either is missing. CI uses the SwiftLint version set in `checks-swift.yml`; a different version on your Mac only warns.
- **swift-lsp**: Swift code navigation for Claude (definitions, references, types), from Xcode's `sourcekit-lsp`.
- **[Swift Concurrency Pro](https://github.com/twostraws/Swift-Concurrency-Agent-Skill), [SwiftUI Pro](https://github.com/twostraws/SwiftUI-Agent-Skill) and [Swift Testing Pro](https://github.com/twostraws/Swift-Testing-Agent-Skill)** by Paul Hudson: review and writing rules for modern Swift. A project's `CODING.md` wins where they differ.

> **Note:** a skill's text becomes instructions to Claude. Keep auto-update off for these skills' marketplaces in `/plugin`, read what changed, then run `/plugin update`.

### Optional, not installed

- [claude-obsidian](https://github.com/AgriciDaniel/claude-obsidian), if you keep project notes in an Obsidian vault.

## Memory and dreaming

Experimental. The design, and what was tested, is in [`docs/dreaming.md`](docs/dreaming.md).

### What memory is here

A project already keeps what it has learned: lessons go in the principles, choices in the decisions log, and the state of a branch in its spec. **Memory** is for the rest: facts that are neither rules nor decisions, such as how something works, where it lives, a tool's quirk or why a bug happened. Each fact is one short note in `docs/memory/`. The notes live beside the other notes, so they're private when `docs/` is, and every agent tool reads them the same way.

Sessions load only the index, `docs/memory/README.md`, which `AGENTS.md` lists and `CLAUDE.md` imports. An agent opens a note only when it matters for the work. A note never overrides the rules, the decisions or the code. An **unverified** note is listed apart, as a hint to check.

### What dreaming does

`agent-workflow dream` runs apart from your sessions, after they've finished. It:

1. **Collects** the project's sessions that have new lines and have been idle for 30 minutes. It covers the main folder and every worktree, including ones since removed, and reads Claude's auto memory too. It reads them and never changes them.
2. **Digests** them: the user's and the agent's text, plus each tool's name and file. It leaves out tool output, thinking and subagents, and caps the size.
3. **Analyzes, verifies and reconciles** them in one `claude -p` call. The model reads the current memory, then checks each claim against the code and the git history. It returns JSON: notes to create, update or archive, conflicts it can't settle, claims it rejected, and proposals for the principles or the decisions log. It only proposes those; it never edits them.
4. **Applies** the result. The script, not the model, writes the notes. It refuses a note that has a secret, an email address, a word from the scrub list, no source, or a bad name. A `confirmed` note whose cited `path:line` or commit doesn't exist is kept as `unverified`. Replaced notes move to `archive/`, and nothing is deleted. The new memory is built beside the old and swapped in only once every check passes.
5. **Reports** what it read, what changed and why, and what needs you. It never commits.

With no new sessions it stops before any model call.

### Running it

```sh
agent-workflow dream --dry-run    # list the sessions it would read
agent-workflow dream              # dream once, in this project
git diff docs/memory              # review; then commit, or undo:
git clean -fd docs/memory; git restore docs/memory
```

The next run won't start until you've committed or undone the last one. Where `docs/` is a repository of its own, run the git commands inside `docs/`. Where `docs/` is git-ignored and isn't a repository, there's no diff to review; the report names the backup that holds the memory from before the run.

Each run's report, the ledger of sessions already read and the last 10 backups are in `~/.local/state/agent-workflow/dream/`. An undone run's sessions stay marked as read. To read everything still on disk again, delete the project's `ledger.tsv` there.

### The daily run

```sh
agent-workflow dream --enable     # this project joins the daily run
agent-workflow dream --disable
```

On macOS, `--enable` installs a launchd job, once, that runs `dream --all` at 13:00. If the Mac is asleep then, it runs when the Mac wakes. A run that's blocked or fails posts a notification. On Linux it prints a crontab line to add. Overlapping runs can't happen: each project has a lock.

Settings, all optional: `DREAM_MODEL` (default `sonnet`), `DREAM_BUDGET_USD` (2), `DREAM_IDLE_MINUTES` (30), `DREAM_HOUR` (13).

### Supported agents

| Agent | Sessions | Tested |
|---|---|---|
| Claude Code | `~/.claude/projects/*/*.jsonl`, and the auto memory | fixtures pinned to 2.1.332's format; a live run |
| Codex | `~/.codex/sessions/**/rollout-*.jsonl[.zst]` (`.zst` needs `zstd`) | fixtures shaped like a real rollout; a live run |
| Cursor and others | not supported: no transcript file found | |

Both formats belong to their tools and may change with any release. The model call itself needs Claude Code, whichever agent wrote the sessions. It runs with `--safe-mode --restricted` and only Read, Grep and Glob, inside the project: no shell, no network, no MCP servers, no plugins.

### Limits

- Claude Code deletes transcripts after 30 days by default (`cleanupPeriodDays`), so a project not dreamed for that long loses them.
- Verification is a model reading the code, and it can be wrong. Your review of the diff is the backstop.
- A forked or resumed session that copies its history into a new file is read twice; the second read should only confirm the same notes.
- A session longer than 24 KB of text is read as its first 6 KB and last 18 KB; the middle is skipped for good.
- Sessions are matched to a project by folder, so a repository at your home folder would take in every session under it.
- A session that fails every run, for example one that always hits the budget, is retried daily at that cost until you look at the reports.

## Updating

Run `agent-workflow` with no arguments. It pulls the clone and installs any new plugin.

Keep in mind:

- **The clone is live.** `~/.claude/CLAUDE.md` links into it, so whatever it has checked out reaches every session at once, including uncommitted edits or another branch. For a bigger change, work in a separate `git worktree` and merge it when it's done.
- **Moved or renamed the clone?** Run its `install.sh` again. The links point into the clone, and nothing else notices when they break.
- **Old clones:** a clone from before the rename, at `~/.claude-workflow`, moves to `~/.agent-workflow` on its next run, and the old `claude-workflow` command is removed.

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
  claude/                a Claude Code hook that asks before editing a protected path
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

## Working on this repository

Turn on this repository's own hooks:

```sh
git config core.hooksPath scripts/hooks
```

They refuse a commit whose changes or message contain a word from `.git/info/scrub-words` (one word or phrase per line). The list lives inside `.git`, so it's never committed. The hooks refuse every commit until the file exists.

Tests:

- `scripts/test-hooks.sh` tests these hooks and those in `core/hooks/`.
- `scripts/test-install.sh` tests `install.sh`.
- `scripts/test-dream.sh` tests `core/dream/` with a fake `claude`.
