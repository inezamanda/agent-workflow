# Spec: feat/one-way-doors

Branch B of `docs/verification-gaps.md` (rule 4). Some actions can't be undone, and today only a short git line in principle 1 covers them, as prose. At the same time, approving every local commit has stopped earning its cost, since planning already settles the detail. This branch puts the maintainer's attention where it matters: a person approves each one-way door, Claude Code's own permissions stop the local ones, and a project can switch off the review of each commit while pushes and protected paths still wait.

A fresh session can carry this out from this file and the files it names.

## Handoff

- **Where:** the local branch `feat/one-way-doors`, from `main`. The spec review is done; its findings are under Review.
- **Each commit:** this repository has no `AGENTS.md`, so commit review is on. Run the tests, show `git diff --stat`, the proposed message and what to look at first, and wait for the maintainer's OK. One OK covers one commit.
- **Tests:** `sh scripts/test-install.sh` at every commit; `dash scripts/test-install.sh` too at commit 2 and before the branch review. Run `scripts/test-hooks.sh` and `scripts/test-dream.sh` once before the branch review.
- **Never:** push, merge, edit existing rows of `docs/decisions.md`, or change a file this spec doesn't name.
- **Wording:** the texts below are the agreed content. Small edits for flow are fine; say what changed when asking for the OK.
- `core/global/` is what `~/.claude/CLAUDE.md` links to, so commit 4 reaches sessions on this machine as soon as the branch is checked out in the main checkout. With no switch in a project, commits and pushes work as now; the new last row of Guard-rails, on anything else that can't be undone, applies at once.

## Context

Facts checked on `main` (9e5d1d2), 16 Dec 2026.

- Principle 1's only door rule is one line: push and open a pull request when asked; never merge, force-push, or change a remote (`core/principles.md:36`).
- Waiting for an OK on each commit is stated in principle 2 (`core/principles.md:43`, show `git status`), principle 6 (`:78`), principle 8 (`:91`, "approved commits"), principle 9 (`:98`, `:101`, `:102`), the global Guard-rails (`core/global/AGENTS.md:16-20`), "Finish a branch" (`core/global/CLAUDE.md:31`) and the reviewer (`core/agents/code-reviewer.md:3,11`).
- `core/claude/settings.json` holds only the `PreToolUse` edit hook; it has no `permissions`.
- `install.sh:317-324` copies `settings.json` when there's none. It never changes one that's there: it prints the whole template when the hook is missing, and says nothing otherwise.
- The tests for that are `scripts/test-install.sh:201` (a fresh copy matches), `:464-468` (`p19`, kept and block printed) and `:469-471` (`p20`, a full copy prints nothing).
- The checks may use git and `jq` (decisions row, `docs/decisions.md:39`); `protected-edit.sh` already needs `jq`.
- `commit-msg` refuses a commit that touches a `CODEOWNERS` path without a `Protected:` line (`core/hooks/commit-msg:81-82`).
- The CI review allows only reading commands and comments (`core/github/review.yml`, `claude_args`), so the new rules don't affect it.
- Where a project has its own `CODEOWNERS`, `install.sh:294-316` already prints the template lines it lacks, so a new line reaches older projects.
- `README.md:3` says the maintainer reviews every commit, and `docs/reference.md:151` describes `core/claude/` as only the edit hook.
- Claude Code's docs (code.claude.com, permissions, permission-modes and settings pages, 16 Dec, through a subagent, and again by the spec reviewer): rules resolve deny, then ask, then allow, and lists merge across files, so a project's `ask` beats a user's or local `allow`. An `ask` on a command's content still prompts in auto mode and bypass mode, offers no "don't ask again" (found by the subagent, not by the reviewer), and is denied in `claude -p`. Rules match each part of a compound command, past `VAR=x` and `timeout`, but not `git -C . push`, `/bin/rm` or `bash -c '...'`. A `*` matches any text, spaces included. A trailing ` *` also matches the bare command, only when it's the rule's one wildcard.

Level: **full**, because it changes the guardrails of every project that installs it. Effort: **M**.

## Design review

| Decision | Chosen | Rejected, and why | Who |
|---|---|---|---|
| The door list | One general list under principle 1; each project adds its own there | A list per file or per tool: copies drift | maintainer (10 Dec) |
| Protected paths | Stay in `CODEOWNERS` only | Repeating them in the door list: a second list | maintainer (10 Dec) |
| What counts as approval | An OK right before the action, naming it and its target; one OK, one action | An approved plan: facts can change between the plan and the run | maintainer (16 Dec) |
| Merges and force-pushes | `deny`: matches "never"; the maintainer can run one with `!` | `ask`: "never" would depend on reading each prompt | maintainer (16 Dec) |
| Other local doors | `ask` rules, which stop mistakes, not a deliberate bypass | A hook that parses commands: more code for the same limit | maintainer (10 Dec) |
| `rm` | One rule, `Bash(rm -*)`: any `rm` that starts with a flag asks, `build/` included | Listing the recursive spellings: longer, and one still slips through. Principles only: untracked files can't be recovered | maintainer (16 Dec, after the spec review) |
| Two approvals for one command | Where Claude Code prompts for the command, approving the prompt is the OK, once the agent has said what it does | An OK in chat and then the prompt: teaches clicking through | maintainer (16 Dec, after the spec review) |
| Replies on the project's own pull requests | Exempt from the doors | An OK for each: they're routine, and can be edited or deleted | maintainer (16 Dec, after the spec review) |
| `AGENTS.md` | Listed in `CODEOWNERS`, since it holds the switch | Only a written rule: with review off, a change to the switch would be committed unasked | maintainer (16 Dec, after the spec review) |
| `git restore`, `git stash clear`, `git switch --discard-changes`, forced `git checkout` and `git worktree remove`, and the long spellings | Also ask, since they lose the same work as the commands the to-do list names | Only the commands the to-do list names: an agent would reach the same loss by the next name | agent, approved with this spec |
| `git restore --staged` and `git clean -n`, which lose nothing | Ask too, since no rule can exempt them. `git reset <file>` and `git status` do the same without a prompt | Dropping the rules they match: the harmful forms would pass | agent, after the spec review |
| Local amend and rebase | No prompt | `ask`: the reflog keeps the old commits, and fixups are routine | agent, following the fixup decision below |
| An existing `settings.json` | `install.sh` prints the rules it lacks | Merging with `jq`: rewrites a protected file unasked. Changes the to-do list's B2 | maintainer (16 Dec) |
| Commit review | A per-project switch in `AGENTS.md`; no line means on | By branch level: replaced on 10 Dec | maintainer (10 Dec) |
| Amend, fixup, rebase when off | Free until the push | Waiting for each: approving rewrites of unread commits | maintainer (16 Dec) |
| What the maintainer sees at the push when off | The whole branch: commits, diff and proof first, the reviewer's findings only after the maintainer's own | Findings beside the diff: the maintainer would check only what the reviewer noticed. Commits and diff stat only: the proof would have to be looked up | maintainer (16 Dec, second grill) |
| Size of a branch when off | Planned at about 600 changed lines outside tests, split when bigger; a judgement, not a measured limit | Principle 9's 15 to 20 commits alone: up to 3,000 unread lines in one push. A hook: more machinery for a planning rule | maintainer (16 Dec, second grill) |
| A light branch when off | No reviewer, as now; the maintainer's look at the push is the only check | A reviewer for each: crosses the 10 Dec no-go, and logic is always full level | maintainer (16 Dec, second grill) |
| Push and pull request | One OK covers both when the question names both; no `ask` rule for `gh pr create` | Two OKs: the branch is already public once pushed | maintainer (16 Dec, second grill) |
| Where the rules live | Each project's `settings.json` | The user's settings: `install.sh` never touches them, and they don't reach other clones. The cost: this repository has only the written Guard-rails | maintainer (16 Dec, second grill) |
| Protected paths when off | The commit, and any rewrite of it, still waits | Reviewing them at the push: the `Protected:` reason would go unread | maintainer (10 Dec) |
| `agent-workflow dream` | Unchanged by the switch | Letting off cover it: its notes need the diff review it was built around | agent, approved with this spec |

## Edge list

Approved with this spec.

| Case | Answer |
|---|---|
| No `settings.json` | Copied whole, as now |
| There, without the hook | Kept; the whole template is printed, hook and rules |
| There with the hook, some rules missing | Kept; only the missing rules are printed, each with its list |
| There with the hook and every rule | Nothing printed |
| A rule only in the project's `allow` | Counts as missing, since it does the opposite |
| An `ask` rule the project has under `deny` | Counts as present, since it's stricter |
| `settings.json` isn't valid JSON, or no `jq` | A message to compare the files by hand; the run goes on |
| `AGENTS.md` without a "Commit review" line | On |
| Off, and a commit touches a `CODEOWNERS` path | Waits for the OK |
| Off, and the notes are private | Same. `AGENTS.md` is git-ignored there, so only Claude's edit hook guards the switch, not `commit-msg` |
| `git checkout <file>` without `--` | Not caught: a rule can't tell it from `git checkout <branch>`. Listed in `CONTRIBUTING.md` |
| A project set up before this branch switches it off | Its old `docs/principles.md` still says to stop before each commit, so `docs/reference.md` says to update that copy first |
| `--force-with-lease`, `push origin -f`, `push origin +main` | Denied |
| `push -uf`, `push --delete`, `push --mirror` | Not denied, but any push asks |

## Tests

All in `scripts/test-install.sh`, written first. Those marked * already pass on today's code, which prints and changes nothing there, so each is proven by applying its mutation instead of by failing first.

| Commit | Test | Mutation it catches |
|---|---|---|
| 2 | `p19` also prints `Bash(git push *)` | The block printed cut down to the hook |
| 2 | `project: lists only the permission rules settings.json lacks` (new case: the template minus one `ask` and one `deny` rule; both are printed with their list, and a rule still there isn't) | Printing every rule, or leaving out `deny` |
| 2 | * `project: keeps a settings.json that lacks rules` (same case, `cmp` with a copy) | Merging into the file |
| 2 | `project: a rule under allow still counts as missing` | Comparing by text search instead of by list |
| 2 | `project: an ask rule the project denies isn't listed`, which also needs another missing rule to be listed | Leaving `deny` out of the `ask` comparison |
| 2 | `project: says so when settings.json can't be read` (invalid JSON that names the hook) | Dropping the fallback, so a broken file looks complete |
| 2 | * `p20` also has no `lacks these permission rules` in the output | Printing when nothing is missing |
| 4 | `project with its own CODEOWNERS is told /AGENTS.md` (added to `p17`) | The line left out of the template |
| 4 | `project's AGENTS.md has commit review on` | The template shipped with it off, or without the line |

Whether the rules match real commands is Claude Code's behaviour, so it's checked live (Done when), not in a test.

## Commits

Sizes count non-test lines added and removed.

### 1. `docs: plan the one-way doors branch` (~150 of prose, S)

This spec, and the decision rows. `docs/decisions.md` gets one row per choice above that outlives the branch: the door list and approval, the `ask` and `deny` rules (naming the 2026-11-28 `PreToolUse` row: static rules are right here because no other list holds these commands), printing rather than merging, and the switch (naming the 2026-11-28 `Protected:` row, which holds because protected commits always wait, and the 2026-12-02 dream row, which is unchanged).

### 2. `feat(install): ask before commands that can't be undone` (~75, M)

`core/claude/settings.json`, beside `hooks`:

```json
"permissions": {
  "deny": [
    "Bash(git push *--force*)",
    "Bash(git push -f*)",
    "Bash(git push * -f*)",
    "Bash(git push * +*)",
    "Bash(gh pr merge *)"
  ],
  "ask": [
    "Bash(git push *)",
    "Bash(git reset *--hard*)",
    "Bash(git clean *)",
    "Bash(git checkout -- *)",
    "Bash(git checkout * -- *)",
    "Bash(git checkout .)",
    "Bash(git checkout * .)",
    "Bash(git checkout -f*)",
    "Bash(git checkout * -f*)",
    "Bash(git checkout *--force*)",
    "Bash(git switch -f*)",
    "Bash(git switch * -f*)",
    "Bash(git switch *--force*)",
    "Bash(git switch *--discard-changes*)",
    "Bash(git restore *)",
    "Bash(git stash drop *)",
    "Bash(git stash clear)",
    "Bash(git worktree remove -f*)",
    "Bash(git worktree remove * -f*)",
    "Bash(git worktree remove *--force*)",
    "Bash(git branch -D *)",
    "Bash(git branch * -D*)",
    "Bash(git branch -d *)",
    "Bash(git branch * -d*)",
    "Bash(git branch *--delete*)",
    "Bash(git tag -d *)",
    "Bash(git tag * -d*)",
    "Bash(git tag *--delete*)",
    "Bash(rm -*)",
    "Bash(rm * -*)"
  ]
}
```

`install.sh:317-324`: keep the copy branch. Reword the hook branch's message to "add this hook and these permission rules to it". Add a last branch for a file that has the hook:

```sh
    elif rules="$(jq -r --slurpfile ours "$repo/core/claude/settings.json" '
        $ours[0].permissions as $o | .permissions as $t |
        (($o.deny - ($t.deny // []))[] | "deny: \(.)"),
        (($o.ask - (($t.ask // []) + ($t.deny // [])))[] | "ask: \(.)")' .claude/settings.json 2>/dev/null)"; then
        if [ -n "$rules" ]; then
            skip ".claude/settings.json lacks these permission rules; add each to its list under permissions, so Claude stops before a command that can't be undone:"
            printf '%s\n' "$rules" | sed 's/^/  /' >&2
        fi
    else
        skip "couldn't read .claude/settings.json (is it valid JSON, and is jq installed?); compare its permissions with $repo/core/claude/settings.json"
    fi
```

Docs in the same commit:

- `README.md` Guardrails: one bullet, "**Claude Code permissions**: ask before a push or a command that loses work, and refuse merges and force-pushes".
- `docs/reference.md`: row 6 in the Guardrails table; "The fifth is Claude Code's" becomes "The last two are"; `:34` says it prints the block or the missing rules; `:151` names the permission rules too.
- `core/CONTRIBUTING.md`, "What the checks can't catch": the rules match a command as it's written, so `git -C . push`, `/bin/rm` or `bash -c` gets past them; `git checkout <file>` without `--` does too, since it looks like switching branches. They cover Claude Code only.

### 3. `docs(principles): a person approves each one-way door` (~20, S)

In `core/principles.md`, replace `:36` with:

```markdown
- Push a branch and open its pull request only when the maintainer asks. Never merge, force-push, or add or change a remote.
- **A person approves each one-way door**, an action that can't be undone or that reaches people outside. Right before it, name the action, its target and what can't be undone, then wait. One OK covers one action, and a step in an approved plan isn't an OK. Where the agent's tool shows a permission prompt for the command, approving it is the OK. The doors:
  - **History:** deleting a branch or tag.
  - **Uncommitted work and files:** `rm -rf`, `git reset --hard`, `git clean`, `git checkout <file>`, `git restore`, `git stash drop`, or the same loss by another command.
  - **Data:** a migration that drops or renames, deletes, bulk updates in production, deleting a backup.
  - **Releases:** a deploy, a store submission, a published package, a release tag.
  - **Messages:** email, SMS, push notifications, posts and webhooks that reach people outside. Replies on the project's own pull requests don't need an OK.
  - **Money:** payments, refunds, billing changes.
  - **Access:** making anything public, changing who has access, creating or revoking keys. A committed secret counts as leaked: stop and say so.
  - **Infrastructure:** deleting cloud resources, changing DNS.
  - **This project's own:** <add them here, the only place they're listed>.
- **Production stays out of the agent's reach.** No deploy keys or production credentials in a session; CI deploys after the maintainer merges. Protected paths are listed only in `CODEOWNERS`.
```

### 4. `feat(project): let a project switch off commit review` (~40, M)

`core/project/AGENTS.md`, after Notes:

```markdown
## Commit review

Commit review: on

<!-- on: the agent stops before each commit, amend, fixup and rebase for the maintainer's OK. off: it commits once the checks pass, and the maintainer reviews the branch at the push. Either way every push, and every commit that touches a path in CODEOWNERS, waits for an OK. Only the maintainer changes this line; without it, commit review is on. -->
```

`core/github/CODEOWNERS`, with the guards: `/AGENTS.md @OWNER`, under a comment that it holds the commit review switch.

`core/principles.md`:

- `:43`: "Show `git status` before each commit" becomes "Check `git status` before each commit, and show it where commit review is on".
- `:78`: the bold text becomes "**The maintainer reviews each commit, or the whole branch at its push where commit review is off; a reviewer agent reviews the spec before any code and the whole branch once, at its end**". The three lists stay as they are, since the findings are shown only after the maintainer's own.
- `:91`: "marks approved commits with their hashes" becomes "marks finished commits with their hashes".
- `:98`: "approves each step" becomes "approves each step, or the branch at its push where commit review is off".
- `:101`: starts "**Where commit review is on, stop before each commit**", the rest as it is. A new bullet follows:

```markdown
- **Where the project's `AGENTS.md` says "Commit review: off"**, commit once the tests pass and the linter and formatter are clean, and amend, fix up and rebase commits that haven't been pushed without asking. A commit that touches a path in `CODEOWNERS`, or a rewrite of one, still waits for the maintainer's OK, with its `Protected:` reason shown. So does every push. Before it, show the whole branch: each commit's message, `git diff --stat` against `main`, the Done when rows with their proof, and what to read first. Say that the reviewer's findings are waiting, and show them, with how each was settled, only once the maintainer has given theirs or said they have none. Plan such a branch at about 600 changed lines outside tests, and split a bigger one, since it's read in one go.
```

- `:102`: "When that commit is already approved" becomes "Where commit review is on and that commit is already approved".

`core/global/AGENTS.md` Guard-rails, replacing the one row with three:

```markdown
| `git commit`, amend, fixup, rebase | Never without my explicit OK, unless the project's `AGENTS.md` says "Commit review: off". First show `git diff --stat` and the proposed message, then wait. One OK covers one commit. With it off, commits that touch a `CODEOWNERS` path still wait. |
| `git push` | Never without my explicit OK, in every project. One OK covers one push, and opening its pull request when the question names both. Never force-push. |
| Anything else that can't be undone or reaches people outside | Never without my explicit OK right before it, naming the action and its target. An approved plan isn't an OK; approving the tool's permission prompt for that command is. Replies on the project's own pull requests are exempt. |
```

`core/global/CLAUDE.md:31`: "commit and push only with the user's OK" becomes "push only with the user's OK, and commit only with it unless the project switched commit review off".

`README.md:3`: "review every commit" becomes "review every commit, or each branch at its push". `docs/reference.md`: a short paragraph on the switch, which says that a project set up earlier needs its `docs/principles.md` updated before switching it off, or the two contradict each other.

`core/agents/code-reviewer.md`: `:3` "as the second reviewer after the maintainer, who reviewed each commit" becomes "independently of the maintainer's own review". `:11` "The maintainer has already reviewed each commit, and you aren't told their findings" becomes "The maintainer reviews the code too, and you aren't told their findings".

### 5. `docs: record branch B's review` (~40, S)

The Review section and Ledger here, and Branch B marked done in `docs/verification-gaps.md`, with B2's "adds them" corrected to "prints the ones missing". Then stop: the push waits for the maintainer.

## Reviews

Both use a fresh general-purpose agent at `effort: "high"`, since this repository has no reviewer of its own. The prompt is `core/agents/code-reviewer.md` with its placeholders filled (agent-workflow: rules and templates installed into other projects; a mistake spreads to each of them), then one line and nothing about the planning:

- Before commit 1 (done, see Review): "Spec review. The spec is `docs/one-way-doors.md`."
- After commit 4, with the tests and proof done: "Branch review. The spec is `docs/one-way-doors.md`. The branch is `feat/one-way-doors` against `main`."

Check each finding against the code. Findings that change a decision go to the maintainer.

## Done when

| Result | Proof | Kept at | Checked by |
|---|---|---|---|
| The install tests pass under `sh` and `dash`, with commit 2's and 4's new checks shown failing first, or by mutation for the two marked * | Run output before and after | `build/proof/test-install.txt` | agent |
| The hook and dream tests still pass | Their output | `build/proof/other-tests.txt` | agent |
| A real project gets the rules, and an older `settings.json` gets only the missing ones listed | `install.sh project` in two scratch repositories with a throwaway `HOME`, output kept | `build/proof/scratch-project.txt` | agent |
| Claude Code stops each listed command, and lets `git status` and a local commit through | In a scratch repository with a local bare remote and made-up files: each command run once without the rules, to show it does its damage, then with them through `claude -p`. The proof is the result's `permission_denials` naming the command, not only unchanged files, since the model may not run it and auto mode's own check may block it. Bypass mode decides; default and auto are run too. It covers one command per rule, and the edge list's `push -uf`, `--delete` and `--mirror` | `build/proof/permissions.txt` | agent |
| In a normal session, an `ask` command shows a prompt | One `git push` tried in that scratch repository | none | maintainer: `claude -p` refuses instead of prompting, and no terminal driver is installed |
| The principles, Guard-rails and switch read clearly and agree with each other | A read-through of each changed file | none | maintainer: wording is judgement |

If a live check shows a rule that doesn't stop its command, stop, fix the spec first, and say so.

## Docs to update

`docs/decisions.md`, `docs/verification-gaps.md`, `README.md`, `docs/reference.md`, `core/CONTRIBUTING.md`, each in the commit named above.

## Not in this branch

- Prompts for deploys, publishing and cloud tools: they differ by project, so each adds its own rules.
- A rule for `git remote`: it stays prose in principle 1, and the change is easy to undo.
- The iOS app's own files: a task in that repository.
- Branch C, and the warning for kept templates that differ.

## Ready for review

- [x] Every claim about existing code has a `path:line`, read at 9e5d1d2.
- [x] Every test names the mutation it catches.
- [x] Every Done when row names its proof, where it's kept and who checks it.
- [x] Every decision names who made it; those marked "agent" were approved with this spec, or are shown to the maintainer with commit 1.
- [x] The edge list is approved with this spec.
- [x] Every commit has a size, and none is over about 200 lines.
- [x] The docs to update are listed.

## Review

Spec review, round 1, 16 Dec 2026: a fresh general-purpose agent at high effort. Each finding was checked against the code before it was accepted.

| # | Finding | Verdict | What was done |
|---|---|---|---|
| 1 | Must: `rm -Rf`, `rm -f -r`, long options and forced `checkout`, `switch` and `worktree remove` get past the `ask` rules | Accepted | One `rm -*` rule (maintainer) and more `git` rules; `git checkout <file>` listed as a gap |
| 2 | Must: rewriting pushed history is both "never" and approvable | Accepted | Out of the door list; "Never force-push" in Guard-rails |
| 3 | Should: the live check passes when nothing ran | Accepted | A baseline run, and `permission_denials` as the proof |
| 4 | Should: three tests can't fail first | Accepted | Two proven by mutation; the third now needs another rule listed |
| 5 | Should: with review off, principle 6's three lists don't fit | Accepted, then settled another way (maintainer, second grill) | The findings wait until the maintainer has given theirs, so the three lists hold |
| 6 | Should: `README.md:3`, `docs/reference.md` and older copies of the principles | Accepted | Added to commits 2 and 4 |
| 7 | Should: the Handoff's "same as now", and "two" rows that are three | Accepted | Corrected |
| 8 | Question: protect `AGENTS.md`? | Yes (maintainer) | Commit 4 |
| 9 | Question: is the permission prompt the OK? | Yes (maintainer) | Commits 3 and 4 |
| 10 | Question: do pull request replies need an OK? | No (maintainer) | Commits 3 and 4 |
| 11 | Question: prompts for `git restore --staged` and `git clean -n`? | Accepted as they are | No rule can exempt them |

Round 2 wasn't run: the fixes are small, and the branch review covers them.

Branch review, 16 Dec 2026: another fresh agent at high effort, given the reviewer file and the branch review line. No Must fix. Each finding was checked against the code before it was accepted, and the fixes were folded into the commits they belong to.

| # | Finding | Verdict | What was done |
|---|---|---|---|
| 1 | Should: `-f` after the argument (`git checkout main -f`) gets past the rules, and `git branch x -D` and `git tag v1 -d` have the same shape | Accepted | 02977f4: rules for the whole group, GNU's `rm junk -rf` included; `git checkout -qf` listed as a gap |
| 2 | Should: `git branch -d` isn't asked about, though the docs say deleting a branch is | Accepted | 02977f4: rules for `-d` before and after the name |
| 3 | Should: "approving the prompt is the OK" doesn't reach `git push` in the texts | Accepted | 82f6459 and 2c09e56: said in principle 1's push bullet and the Guard-rails push row |
| 4 | Should: nothing shipped says that dream's notes still wait when review is off | Accepted | 2c09e56: in principle 9 and the switch's comment |
| 5 | Should: `dontAsk` mode refuses rather than asks | Accepted | 02977f4: `docs/reference.md` |
| 6 | Question: with review off, what if a finding needs the maintainer's decision, or there was no reviewer? | Accepted | 2c09e56: such a finding is asked as a plain question, and the sentence applies only where a reviewer ran |
| 7 | Question: an `ask` rule on `git commit *Protected:*`? | Rejected | It misses `git commit -F`, and with review on it would ask twice for one commit. `commit-msg` still wants the line, and the push shows each message |

The three lists from principle 6:

- **Found by both:** none. The maintainer gave one go for the branch's commits after the second grill, so there were no per-commit findings to compare.
- **Found only by the reviewers:** the findings in both tables.
- **Found only by the maintainer:** none yet; their look at the branch comes at the push.

The maintainer tried `git push origin x` in a normal session on 16 Dec: the prompt named the rule, said that it overrides auto mode, and offered only Yes and No.

The texts under Commits are the ones agreed before the build; the two tables above say where the committed wording differs.

## Ledger

| # | Commit | Hash | Maintainer's notes |
|---|---|---|---|
| 1 | docs: plan the one-way doors branch | 70ff55e | OK, after a second grill; then one go for the rest of the branch |
| 2 | feat(install): ask before commands that can't be undone | 02977f4 | Committed by the session; review findings 1, 2 and 5 folded in |
| 3 | docs(principles): a person approves each one-way door | 82f6459 | As 2; finding 3 |
| 4 | feat(project): let a project switch off commit review | 2c09e56 | As 2; findings 3, 4 and 6 |
| 5 | docs: record branch B's review | this commit | As 2 |

Next: the maintainer reads the branch, then the push and its pull request. Merging is theirs.
