# agent-workflow

A setup for working with [Claude Code](https://claude.com/claude-code) and other coding agents. The agent writes the code. You make the decisions, review every commit or each branch at its push, and understand each step.

- **Instructions**: how an agent plans, proves, reviews and commits work, in every session and project.
- **Guardrails**: git hooks, CI checks and a Claude Code hook that catch mistakes such as committing to `main` or editing a protected file.
- **Templates**: a spec, a decisions log and an edge list per branch, plus a contributing guide and a PR template.
- **Plugins**: a curated set for Claude Code, with extras for Swift and SwiftUI apps.
- **Memory** (experimental): project facts in `docs/memory/`, kept accurate from finished sessions by `agent-workflow dream`.

Tuned for Apple-platform apps; most of it works for any project. Built for one maintainer's use, and you're welcome to borrow from it.

## Quick start

**1. Set up your machine** (once, on a Mac or a Linux VM):

```sh
git clone https://github.com/inezamanda/agent-workflow.git ~/.agent-workflow
~/.agent-workflow/install.sh
```

It links `~/.claude/CLAUDE.md` to `core/global/CLAUDE.md` (an existing one is backed up first), adds an `agent-workflow` command in `~/.local/bin`, and installs the [plugins](#plugins). Every step is skipped if already done, so it's safe to rerun. Read [`install.sh`](install.sh) before running it.

**2. Set up a project**, at its repository root:

```sh
agent-workflow project             # any project
agent-workflow project --apple     # a Swift or SwiftUI app
```

It never overwrites a file that's already there. [`docs/reference.md`](docs/reference.md) lists every file it adds.

**3. Finish by hand:**

1. Write the words that must never reach the repository (real names, for example) in `.git/info/scrub-words`, one per line. Until the file exists, every commit is refused. It lives inside `.git`, so it's never committed.
2. Fill in the `<placeholders>` in the copied files; fill in or delete the `<!-- notes -->`.
3. Add a `CLAUDE_CODE_OAUTH_TOKEN` secret to the GitHub repository, for `review.yml` (make it with `claude setup-token`).
4. Protect `main` with a ruleset: require a pull request and the `checks` status, and block force pushes.
5. In each plan, pick a level from `principles.md`: **full** for projects that hold people's data, money or credentials, **light** for the rest.

## Guardrails

Hooks and CI check every commit and pull request, whatever agent tool made them:

- **`pre-commit`**: no commit on `main`, no word from the scrub list, a warning past 200 changed lines.
- **`commit-msg`**: [Conventional Commits](https://www.conventionalcommits.org/), no scrub-list word, a `Protected:` line when the commit touches a protected path.
- **CI** (`checks.yml`): both hooks again on every commit of a pull request.
- **GitHub ruleset**: set by hand on `main`.
- **Claude Code hook**: asks before Claude edits a protected path (`.github/CODEOWNERS` is the one list).
- **Claude Code permissions**: ask before a push or a command that loses work, such as `rm -rf` or `git reset --hard`, and refuse merges and force-pushes.

They guard against mistakes, not against someone determined to get past them. The full table and what they can't catch: [`docs/reference.md`](docs/reference.md) and `CONTRIBUTING.md`.

## Plugins

`core/global/CLAUDE.md` sets how these work together. Each is someone else's project, installed from its own marketplace, not copied here.

- [superpowers](https://github.com/obra/superpowers): brainstorming, debugging and verifying skills.
- [mattpocock-skills](https://github.com/mattpocock/skills): `grill-me` questions a design in rounds while planning a branch; the spec template stays the written plan.
- [caveman](https://github.com/JuliusBrussee/caveman): terse replies in routine chat.
- [ponytail](https://github.com/DietrichGebert/ponytail): the smallest change that solves the task.
- [graphify](https://github.com/Graphify-Labs/graphify): a code graph to query before searching files. Needs [uv](https://docs.astral.sh/uv/); without it, the script skips graphify and says so.

With `--apple`: Apple's Xcode plugin (local scope; needs Xcode 27 or later), swift-lsp, SwiftLint and swift-format, and Paul Hudson's [Swift Concurrency Pro](https://github.com/twostraws/Swift-Concurrency-Agent-Skill), [SwiftUI Pro](https://github.com/twostraws/SwiftUI-Agent-Skill) and [Swift Testing Pro](https://github.com/twostraws/Swift-Testing-Agent-Skill).

> A skill's text becomes instructions to Claude. Keep auto-update off for these marketplaces in `/plugin`, read what changed, then run `/plugin update`.

Without the plugins, the principles and templates still work: delete the plugin parts of `core/global/CLAUDE.md` ("Which skill to use", "graphify" and "Voice").

## Memory and dreaming

Experimental. Facts that are neither rules nor decisions (how something works, a tool's quirk, why a bug happened) are short notes in `docs/memory/`. Sessions load only its index. `agent-workflow dream` reads finished sessions, checks each claim against the code, and updates the notes. When `docs/` is a repository of its own, it commits each run's notes there, and you skim `git log` and revert what's wrong; otherwise it never commits, and you review the diff.

```sh
agent-workflow dream --dry-run    # list the batches it would read
agent-workflow dream              # dream once, in this project
agent-workflow dream --enable     # join the daily run
```

Design and tests: [`docs/dreaming.md`](docs/dreaming.md). Settings, supported agents and limits: [`docs/reference.md`](docs/reference.md).

## Updating

Run `agent-workflow` with no arguments: it pulls the clone and installs any new plugin. The clone is live, because `~/.claude/CLAUDE.md` links into it, so work on a bigger change in a separate `git worktree`. If you move the clone, run its `install.sh` again.

## More

[`docs/reference.md`](docs/reference.md) has what a project gets, special cases (existing files, parent `CLAUDE.md`, private notes), and the repository layout.

To work on this repository:

```sh
git config core.hooksPath scripts/hooks
```

Tests: `scripts/test-hooks.sh`, `scripts/test-install.sh`, `scripts/test-dream.sh`.

## License

[MIT](LICENSE). The plugins in [Plugins](#plugins) have their own licenses.
