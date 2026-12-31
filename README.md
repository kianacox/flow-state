# flow-state

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Agents write code fast. Review is the bottleneck.** flow-state turns an idea into a stack of small, tested, agent-reviewed PRs that you can understand from the ground up.

It is a Claude Code plugin: a set of [skills](https://code.claude.com/docs/en/skills) that take a change from plan to pull requests. Run it with cloud agents or with local agents.

[Quick start](#quick-start) · [See a real run](#see-a-real-run) · [The core flow](#the-core-flow) · [Skills](#skills) · [Make it your own](#make-it-your-own)

## Why this exists

I'm a senior software engineer, and I adapted flow-state from the plugin I use at work. Agents gave me far more code, but review didn't get any faster.

Large PRs are hard for everyone. Humans lose bugs in them, and so do review agents. So I started with tracer bullets: thin slices that go through every layer the change needs, each delivering something of value. In a small PR, bugs have fewer places to hide. Read in order, the stack shows you how the feature was built from the ground up.

Then I moved the human effort left. You do the hard thinking first: the plan, the architecture and the slices. Once you approve the slices, agents build under strict rules, and their work passes several checks before it reaches you.

### What shaped it

- **[Matt Pocock's skills](https://github.com/mattpocock/skills):** the base for most of the skills.
- **[pstack](https://github.com/cursor/plugins/tree/main/pstack), by Lauren Tan:** the worker rules, the proof levels and the comment sweep.
- **The Pragmatic Programmer:** tracer bullets, root causes, and "don't assume it, prove it".
- **Anthropic's published guidance:** my north star for how to work with agents.
- **My own engineering experience:** the slicing rules.

The full attributions are in [Credits](#credits).

## Who does what

**You decide, before any code is written:**

1. Answer questions until the plan has no open decisions.
2. Review the spec, which is a GitHub issue.
3. Approve the slice plan.

**Agents then run with no stops. For each slice, they:**

1. Write tests first, at the seams that you agreed.
2. Get a review from a fresh agent, against your coding standards and the spec.
3. Get that review fact-checked by a second fresh agent, then fix what is left.
4. Open a PR with evidence, the merge danger and a short QA plan.
5. Watch CI and fix the checks that fail. A fresh agent checks each fix before the push. They report any failure that they cannot fix, and [never hide one](#no-silenced-checks).

**You review and merge.** flow-state never merges.

## Start it, then walk away

The spec and the slices are GitHub issues, so any session can pick them up. You choose where the agents run:

- **Cloud agents:** plan on your laptop. Start a cloud session on the repo, and run `/flow-state:implement-spec <spec number>`. Close the laptop, and come back later to a stack of PRs.
- **Local agents:** run the same command in your terminal. Keep the computer awake until the run ends.

Cloud sessions need their own plugin setup. See [Cloud sessions](#cloud-sessions).

## See a real run

This is a small demo in a sandbox repo, with one spec and two slices:

| Step | Result |
|---|---|
| Spec | [#2 Due dates and overdue filter](https://github.com/kianacox/flow-state-sandbox/issues/2) |
| Slices | [#3 Due dates on todos](https://github.com/kianacox/flow-state-sandbox/issues/3), then [#4 Overdue filter](https://github.com/kianacox/flow-state-sandbox/issues/4) |
| First PR | [#5 Add due dates to todos](https://github.com/kianacox/flow-state-sandbox/pull/5): +97 −4, CI green |
| PR stacked on it | [#6 Add an overdue filter](https://github.com/kianacox/flow-state-sandbox/pull/6): +54 −2, CI green |

## Quick start

You need Claude Code, git, and the [`gh`](https://cli.github.com/) CLI, signed in. Your code must be in a GitHub repo.

1. Install the plugin in Claude Code:
   ```
   /plugin marketplace add kianacox/flow-state
   /plugin install flow-state@flow-state
   ```
2. Open Claude Code in your repo. For a new repo, or an existing repo with no hooks, CI or `AGENTS.md` yet, run:
   ```
   /flow-state:setting-up-repo
   ```
   Claude checks the repo, asks about your stack and rules, and adds what is missing.
3. Run:
   ```
   /flow-state:grilling <your idea>
   ```
   Claude asks you questions until the plan has no open decisions.
4. When the grilling is done, run `/flow-state:to-spec`. It writes the spec as a GitHub issue. Then continue with [the core flow](#the-core-flow).

## The core flow

```mermaid
flowchart TD
  grill["/grilling<br/>stress-test the idea"] --> spec["/to-spec<br/>spec issue, label spec"]
  spec --> slices["/to-slices<br/>slice plan"]
  slices --> approve{"you approve<br/>the plan"}
  approve --> subs["slice sub-issues<br/>with blocked-by links"]
  subs --> impl
  subgraph impl["/implement-spec: one PR per slice, in parallel worktrees"]
    direction LR
    tdd["tdd"] --> sweep["comment sweep"] --> review["code-review<br/>+ fact-checker"] --> fix["fix the review"] --> pr["pr + qa-plan"] --> ci["fixing-ci<br/>in the background"]
  end
  impl --> stack(["stacked PRs, CI green"])
  stack --> merge(["you review and merge"])
  subgraph later["After the run"]
    autofix["Auto-fix<br/>later CI events"]
    fmc["/fixing-merge-conflicts<br/>after merges"]
  end
  merge -.-> later
  style later stroke-dasharray: 5 5
```

1. **`grilling`** asks you rounds of numbered questions, each with a recommended answer. It ends with a summary and a `## Test seams` section that you agree.
2. **`to-spec`** writes the spec as a GitHub issue with the label `spec`. The issue body is the spec. A later change edits the body and adds a `## Spec update` comment.
3. **`to-slices`** plans the slices and shows the plan in chat. Then it waits for your approval. This is the only stop in the flow. After you approve, it creates one sub-issue of the spec for each slice, with the label `slice`. It sets GitHub "blocked by" dependencies between the slices.
4. **`implement-spec`** runs to the end with no stops. It builds every slice that is ready at the same time, each in its own git worktree. For each slice:
   1. An implementer builds it test-first with `tdd`, and commits.
   2. A comment sweep removes code comments in a `chore: remove code comments` commit.
   3. A new subagent reviews it with `code-review`. A fact-checker confirms or drops each finding, and finds the ones that clash.
   4. One implementer fixes what the review found. [Rules settle the clashes](#when-the-standards-the-spec-and-the-code-disagree).
   5. `pr` writes the body. The skill pushes the branch and opens the PR.
   6. A background subagent runs `fixing-ci` until the checks are green, or until only failures with no honest fix are left.
5. **Stacked PRs.** Each slice PR targets the branch of the slice it depends on. A slice with no dependency targets the default branch. When a lower branch changes, `fixing-merge-conflicts` rebases every PR above it.

Branch names follow `<spec#>-<slice#>-<slug>`. For example, `12-14-add-filter` is slice `#14` of spec `#12`. The skills read the spec and slice numbers from the branch name.

flow-state never merges. Then you:

1. Review the PRs.
2. Merge the PRs in one of the ways in [Merging a stack](#merging-a-stack). Read that section first: a PR can show as merged while its code never reached the default branch.
3. After a merge, run `/flow-state:fixing-merge-conflicts` on a PR that shows conflicts.

Later CI failures go to Claude Code's built-in **Auto-fix** feature. Auto-fix needs the [Claude GitHub App](https://github.com/apps/claude) on the repo.

### When the standards, the spec and the code disagree

The run does not stop to ask you. Rules decide, and you see each decision before you merge.

**A review finding can clash with the other axis.** For example, a standard says "every list endpoint is paginated" and the spec says "export all rows in one response". `code-review` keeps the Standards and Spec sections separate, and shows the clash under `## Conflicts` with the rule that settles it:

1. The agent meets both, when it can.
2. A standard that protects security or prevents data loss wins over the spec.
3. In every other case, the spec wins.

The PR lists the standard or the spec line that lost under Merge Danger.

**The code does not match the spec.** The code changes. Agents never edit the spec to fit the code. Only a person changes the spec.

**The spec cannot be built.** The agent builds the closest safe version, and the run continues. The gap is in the PR, under Merge Danger.

`implement-spec` repeats each gap and each unmet line in its final report. Then you can change the spec, change the standard, or keep the result.

## Merging a stack

"Merged" on GitHub means merged into the PR's **base branch**. In a stack, that is often the branch of the PR below, not the default branch.

A **GitHub stack** is a set of PRs that are linked on GitHub, not only based on each other. When a PR is in one, its merge box shows a map of the stack. Check this before you merge:

> [!WARNING]
> Merging the top PR does two different things. In a GitHub stack, it lands **the whole stack**. Without one, it merges **into the branch below only**.

Use the first way that fits. The examples have three PRs: #1 is based on `main`, #2 on the branch of #1, and #3 on the branch of #2.

### 1. With a GitHub stack

This is the safest way, because GitHub moves the PRs for you. If your PRs are not linked, [link them](#link-prs-that-are-already-open) first.

- **One at a time:** merge #1. GitHub rebases the rest and points #2 at `main`. Then merge #2, then #3.
- **All at once:** merge #3. #1 and #2 land with it. Merging #2 lands #1 and #2, and leaves #3 open.

### 2. Without a GitHub stack, bottom-up

1. Merge #1 into `main`.
2. **Before you merge #2, change its base to `main`.** Select **Edit** next to the PR title, then pick `main` as the base. Do the same for every other PR based on the branch of #1. GitHub does this itself when the branch of #1 is deleted, but check the base each time.
3. If #2 shows conflicts, or commits from #1, run `/flow-state:fixing-merge-conflicts` on it.
4. Merge #2. Repeat from step 2 for #3.

If you skip step 2, #2 goes into a branch that is already merged. It shows as merged, but its code is not in `main`.

### 3. Without a GitHub stack, top-down

Use this to land the stack as one combined change.

1. Merge #3 into the branch of #2.
2. Merge #2 into the branch of #1.
3. Merge #1 into `main` last. Nothing is in `main` until you do.
4. Close the slice issues of #2 and #3 by hand. A `Closes` line takes effect only when its PR merges into the default branch, so only the issue of #1 closes itself.

### Link PRs that are already open

This works for any open PRs in one repo, also PRs that flow-state did not make. Each PR's base must be the branch of the PR below it, in one straight line. PRs from forks cannot be linked.

1. Open one of the PRs on GitHub. A banner offers to turn the PRs into a stack.
2. Select the banner. It shows the PRs in order, from top to bottom.
3. Check the order, and confirm. Each PR now shows the stack map.

When two PRs are based on the same branch, only one of them can be in the stack. Merge the other one [bottom-up without a GitHub stack](#2-without-a-github-stack-bottom-up).

### Check that a merged PR reached the default branch

Run this in a clone of the repo, with git 2.38 or later. Replace `5` with the PR number, and `main` with your default branch in all three places:

```sh
git fetch origin main && git fetch origin pull/5/head &&
  if tree=$(git merge-tree --write-tree origin/main FETCH_HEAD); then
    git diff --stat origin/main "$tree"
  else
    echo "$tree"; false
  fi || echo "Cannot tell"
```

It tries the merge in memory, and changes no branch or file of yours.

| Result | Meaning |
|---|---|
| No file list | The PR's changes are in `main` |
| A file list | These changes are missing. The list includes missing changes from the PRs below it |
| `Cannot tell` | A command failed, or the PR conflicts with `main`. Read the message above it, and compare the PR with `main` by hand |

The check compares content, so it also works after a squash or a rebase merge. When someone changed the same lines in `main` after a squash or a rebase, it can say `Cannot tell` or list files that did land.

### Recover missing commits

1. On the merged PR, find the branch it was merged into. That branch holds the missing commits.
2. Open a new PR from that branch into the default branch. If the branch was deleted, make a new one from the merged PR, and use that:
   ```sh
   git fetch origin pull/5/head && git push origin FETCH_HEAD:refs/heads/recover-5
   ```
3. Copy the `Closes` lines of the lost PRs into the new PR, so that their issues close.
4. If the new PR shows conflicts, run `/flow-state:fixing-merge-conflicts` on it.
5. Merge it, and run the check again for each lost PR.

This happened in this repo: [#4](https://github.com/kianacox/flow-state/pull/4) and [#5](https://github.com/kianacox/flow-state/pull/5) showed as merged, but their code was not in `main`. [#6](https://github.com/kianacox/flow-state/pull/6) landed it.

## No silenced checks

Green CI must mean that the code works. A **bypass** is a change that lets a check pass while the problem is still there: `npm test || true`, a skipped test, a lint rule switched off, a lower threshold. flow-state agents are told never to make one.

- **A fresh agent judges each CI fix** before the push: is the problem fixed, or hidden? It sees the diff and the original failure, but not the reasoning of the agent that made the fix. Fixes in a lower PR of the stack get the same check.
- **A hidden problem is not pushed.** The agent gets one more try. After a second "hidden", CI stays red, and the report says what was tried and why it is stuck.
- **`code-review` reports a bypass as a hard violation**, also in a repo with no documented standards and no spec.
- **A check changes only when the spec says so.** The PR lists each changed or removed check under Merge Danger, with the spec line that requires it.
- **Skipped checks are named**, for example "green, 2 skipped: docs, e2e". They do not fail the PR.
- **Bypasses that were already there** are reported and not changed, because some are intended.

Agents follow these rules as instructions. They lower the risk, and cannot remove it.

## Other ways to install

[Quick start](#quick-start) installs the plugin in your terminal.

### Cloud sessions

1. Go to [claude.ai/customize/plugins](https://claude.ai/customize/plugins).
2. Add the marketplace `kianacox/flow-state`, and turn on `flow-state`.
3. Start a new session.

A plugin that you install only in your local terminal does not reach cloud sessions. Add it in both places to use it in both.

### Make it your own

To change the skills, run the plugin from your own clone:

1. If you installed flow-state from GitHub, remove that version. Both versions have the same name.
   ```
   claude plugin uninstall flow-state@flow-state
   claude plugin marketplace remove flow-state
   ```
2. Clone the repo, and install from the clone:
   ```
   git clone https://github.com/kianacox/flow-state.git
   claude plugin marketplace add ./flow-state
   claude plugin install flow-state@flow-state
   ```
3. Edit the files in `plugins/flow-state/skills/`.
4. Run `/reload-plugins`, or start a new session, to load your edits. You do not need to change the version.

Keep the whole `plugins/flow-state` folder together. The skills call each other by their `flow-state:` names and share [`WORKER.md`](#the-worker-file), so a skill folder that you copy out on its own can break.

To use your edits in cloud sessions, push them to a fork. Then add the fork as the marketplace in [Cloud sessions](#cloud-sessions).

### Requirements

| Need | Why |
|---|---|
| git | Branches, worktrees and rebases |
| [`gh`](https://cli.github.com/), signed in | All GitHub calls. In cloud sessions, the GitHub proxy handles the sign-in |
| A GitHub repo | Specs and slices are issues. Work ships as PRs |

All GitHub calls use `gh api` with REST endpoints, and `gh run` for CI runs. The skills never use `gh pr`, `gh issue` or GraphQL, because cloud sessions reject GraphQL.

## Skills

Claude starts these skills when they fit the task. To start one yourself, type `/flow-state:<skill>`. The **Needs** column lists what a skill needs on top of the [requirements](#requirements).

### Setup

| Skill | What it does | Needs |
|---|---|---|
| `setting-up-repo` | Makes a repo ready for agents, in any stack. It holds no tool picks: it reads what the repo uses, proposes the rest, and you decide in the interview. For a new repo, it builds a minimal project from your answers, uses lefthook for the git hooks, and creates the GitHub repo. For an existing repo, it keeps your tools, shows a gap table, waits for your approval, and opens one PR. It adds git hooks, Conventional Commits, CI, `AGENTS.md`, coding standards, a cloud-session install that runs the command you agreed, git guardrails and a branch ruleset | Admin rights on the repo, for the ruleset and the workflow token setting |

### Plan

| Skill | What it does | Needs |
|---|---|---|
| `grilling` | Asks you rounds of questions until a plan has no open decisions, and agrees the test seams | |
| `to-spec` | Turns the conversation into a spec, and publishes it as a GitHub issue with the label `spec` | |
| `to-slices` | Breaks the spec into slices that ship alone, waits for your approval, then creates one sub-issue per slice with "blocked by" dependencies | GitHub sub-issues and issue dependencies |
| `domain-modeling` | Builds the glossary and records ADRs in your repo | |
| `codebase-design` | Gives words for module depth and seams. `tdd` uses it | |

### Build

| Skill | What it does | Needs |
|---|---|---|
| `implement-spec` | Builds each slice as its own PR in parallel worktrees, stacks the PRs by base branch, and fixes each PR's CI. Never merges | A spec with slice sub-issues from `to-slices` |
| `tdd` | Red → green loop at the agreed seams | |
| `code-review` | Reviews the diff on two axes: the repo's coding standards, and the slice and spec issues. It always looks for [bypasses](#no-silenced-checks). A fact-checker confirms or drops each finding. Findings that clash are shown with the rule that settles them | A spec, for the Spec axis. Without one, only the Standards axis runs |

### Ship

| Skill | What it does | Needs |
|---|---|---|
| `pr` | Writes the PR body: issue lines, base line, summary, evidence, merge danger with each changed check, and QA plan. Run `/flow-state:pr [slice#]` on any branch to push it and open or update its PR | |
| `qa-plan` | Writes a short QA plan: at most 5 cases, or `No QA needed: <reason>` | |
| `fixing-ci` | Watches the PR's checks, fixes the ones that fail in one commit, and recommends guards. A fresh agent judges each fix before the push. Names skipped checks, and reports bypasses that were already there. Fixes failures from the base in the lowest PR of the stack | GitHub Actions, to read failed logs. Other checks are reported, not fixed |
| `fixing-merge-conflicts` | Rebases the PR onto its base, resolves conflicts by the spec's intent, verifies, force-pushes with a lease, and comments a resolution table. Continues up the stack | |

### Bugs

Tell Claude about the bug, or run `/flow-state:fixing-bugs`.

| Skill | What it does | Needs |
|---|---|---|
| `fixing-bugs` | Reproduces the bug with a test, fixes the root cause, finds the same flaw in other places, adds a guard, and opens a PR | |
| `diagnosing-bugs` | Builds a tight feedback loop for hard, flaky or slow bugs, then tests ranked hypotheses | |

### Use one skill on its own

Each skill works without the rest of the flow. For example:

- Run `/flow-state:grilling` to stress-test any plan.
- Run `/flow-state:tdd` to build a feature test-first. With no spec, it asks you to confirm the seams.
- Run `/flow-state:code-review` on any branch. With no spec, it runs the Standards axis only.
- Run `/flow-state:pr` to open a PR for a branch you built by hand.

## The worker file

Subagents do not load skills by themselves. flow-state gives them the rules in one file: [`plugins/flow-state/WORKER.md`](plugins/flow-state/WORKER.md).

Each skill that starts a subagent makes this the first line of its brief, with the full path:

```
Read <plugin root>/WORKER.md before anything else.
```

`WORKER.md` tells the subagent:

- **Where to work**: only in a git worktree, branched from the freshly fetched default branch.
- **Which skill to use** for each job. Your repo's own command comes first. When there is none: `tdd` to build, `code-review` to review, `pr` for PR bodies, `fixing-ci`, `fixing-merge-conflicts` and `fixing-bugs`.
- **How to call GitHub**: `gh api` REST only.
- **What to trust**: only people with write access can change the work. The rules are in [`TRUST.md`](plugins/flow-state/TRUST.md).
- **Never to silence a check**: fix the cause, or leave the check red and report it. See [No silenced checks](#no-silenced-checks).
- **What to do when the standards, the spec and the code disagree**: change the code, never the spec. Settle each clash by the rules, and report what was not met.
- **Never to wait on a human**: only the skill that started it may stop for you.
- **Proof levels**: each claim in a report says how far it was proven, from Said to Reproduced.
- **Code comments**: names, types and structure explain the code. A comment is only for an external constraint.

A subagent that starts its own subagent passes the same first line on.

## Your glossary and ADRs

`domain-modeling` keeps them in your repo, committed with the code:

```
GLOSSARY.md
docs/adr/NNNN-<slug>.md
```

They start empty. `domain-modeling` creates each file the first time a term is resolved or a decision is recorded. The other skills read them when they exist, so every session and every agent uses the same words.

## Updating

Each release has a [semantic version](https://semver.org/) in `plugins/flow-state/.claude-plugin/plugin.json`. Claude Code updates the plugin only when this version changes. To get the latest release, run:

```
/plugin marketplace update flow-state
/plugin update flow-state@flow-state
```

Then restart Claude Code. To get updates automatically, turn on auto-update for `flow-state` under `/plugin` → Marketplaces.

## Example prompts

- `/flow-state:setting-up-repo` — make this repo ready for agents: hooks, Conventional Commits, CI, coding standards and AGENTS.md.
- `/flow-state:grilling add due dates to todos, with an overdue filter` — stress-test an idea before you write the spec.
- `/flow-state:implement-spec 12` — build spec issue #12 as one reviewed, green PR per slice.

## Data and permissions

flow-state collects no data and sends nothing to a service of its own. It works in your repo and on GitHub, as the signed-in user, through `gh`.

- **It runs without a stop** after you approve the slices: it commits, pushes and opens pull requests. It never merges.
- **It force-pushes** with a lease, only to slice branches and to pull requests in the same stack as the one you name.
- **It trusts only people with write access** to change what it builds. It never builds, runs or pushes to a pull request from a fork.
- **It changes repo settings and adds hooks** only after you approve each one.

The [plugin README](plugins/flow-state/README.md#data-and-permissions) has the full list. See also [Privacy](PRIVACY.md).

## Feedback

Found a bug, or have an idea? [Open a GitHub issue](https://github.com/kianacox/flow-state/issues). To report a vulnerability, see [SECURITY.md](SECURITY.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- `pr`: I took the Summary section's visuals and guidance from [Dex Horthy](https://github.com/dexhorthy)'s [`show-me`](https://github.com/humanlayer/skills/blob/main/plugins/show-me/skills/show-me/SKILL.md) skill in [humanlayer/skills](https://github.com/humanlayer/skills) (MIT). I adapted other parts from Matt Pocock's `pr` skill. See `plugins/flow-state/skills/pr/CREDITS.md`.
- `WORKER.md` and `implement-spec`'s comment sweep: I adapted the worker rules, the proof levels and the comment rules from [Lauren Tan](https://github.com/poteto)'s [pstack](https://github.com/cursor/plugins/tree/main/pstack) (MIT): `poteto-mode`, `blast-radius`, `no-comments` and the `comment-sicko` agent.
- I adapted the other skills from [Matt Pocock's skills](https://github.com/mattpocock/skills) (MIT).

The licence notices of these projects are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md). flow-state is under the [MIT License](LICENSE).
