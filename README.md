# flow-state

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

`flow-state` is a Claude Code plugin. It takes a change from an idea to a stack of small, reviewed pull requests with green CI. It adds a check at each step, so you can trust the result. It runs in a local terminal and in Claude Code cloud sessions.

A skill is a set of instructions that Claude loads when a task needs it. You can also start a skill when you type its command. [Read more about skills](https://code.claude.com/docs/en/skills).

## 30-second start

You need Claude Code, git, and the [`gh`](https://cli.github.com/) CLI, signed in. Your code must be in a GitHub repo.

1. Install the plugin in Claude Code:
   ```
   /plugin marketplace add kianacox/flow-state
   /plugin install flow-state@flow-state
   ```
2. Open Claude Code in your repo. When the repo is new, or has no hooks, CI or `AGENTS.md` yet, run:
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

To use the plugin in cloud sessions, see [Install](#install).

## Why this exists

Agents write code fast. Trust is the slow part. Each skill adds one check:

- You stress-test the idea before you build.
- The spec is a GitHub issue that you can review.
- You approve the slice plan before any code is written.
- Each PR is one small slice that ships alone.
- Tests come first, at seams that you agreed.
- A fresh agent reviews the code against your standards and the spec, and a second fresh agent fact-checks the review.
- Each PR body gives evidence, the merge danger and a short QA plan.

The skills are adapted from skills by Matt Pocock, Lauren Tan and Dex Horthy (see [Credits](#credits)). flow-state keeps everything in git and on GitHub, so it works in cloud sessions, which keep nothing between runs.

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
  stack --> merge(["you review and merge, bottom-up"])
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
   3. A new subagent reviews it with `code-review`. A fact-checker confirms or drops each finding.
   4. One implementer fixes what the review found.
   5. `pr` writes the body. The skill pushes the branch and opens the PR.
   6. A background subagent runs `fixing-ci` until the checks are green.
5. **Stacked PRs.** Each slice PR targets the branch of the slice it depends on. A slice with no dependency targets the default branch. When a lower branch changes, `fixing-merge-conflicts` rebases every PR above it.

Branch names follow `<spec#>-<slice#>-<slug>`. For example, `12-14-add-filter` is slice `#14` of spec `#12`. The skills read the spec and slice numbers from the branch name.

flow-state never merges. Then you:

1. Review the PRs.
2. Merge each PR after the PRs it depends on. In a stack, merge bottom-up. If GitHub does not retarget the next PR onto the default branch, retarget it.
3. After a merge, run `/flow-state:fixing-merge-conflicts` on a PR that shows conflicts.

Later CI failures go to Claude Code's built-in **Auto-fix** feature. Auto-fix needs the [Claude GitHub App](https://github.com/apps/claude) on the repo.

## Install

### In a terminal

```
/plugin marketplace add kianacox/flow-state
/plugin install flow-state@flow-state
```

### In cloud sessions

1. Go to [claude.ai/customize/plugins](https://claude.ai/customize/plugins).
2. Add the marketplace `kianacox/flow-state`, and turn on `flow-state`.
3. Start a new session.

A plugin that you install only in your local terminal does not reach cloud sessions. Add it in both places to use it in both.

### Requirements

| Need | Why |
|---|---|
| git | Branches, worktrees and rebases |
| [`gh`](https://cli.github.com/), signed in | All GitHub calls. In cloud sessions, the GitHub proxy handles the sign-in |
| A GitHub repo | Specs and slices are issues. Work ships as PRs |

All GitHub calls use `gh api` with REST endpoints. The skills never use `gh pr`, `gh issue` or GraphQL, because cloud sessions reject GraphQL.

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
| `code-review` | Reviews the diff on two axes: the repo's coding standards, and the slice and spec issues. A fact-checker confirms or drops each finding | A spec, for the Spec axis. Without one, only the Standards axis runs |

### Ship

| Skill | What it does | Needs |
|---|---|---|
| `pr` | Writes the PR body: issue lines, base line, summary, evidence, merge danger and QA plan. Run `/flow-state:pr [slice#]` on any branch to push it and open or update its PR | |
| `qa-plan` | Writes a short QA plan: at most 5 cases, or `No QA needed: <reason>` | |
| `fixing-ci` | Watches the PR's checks, fixes the ones that fail in one commit, and recommends guards. Fixes failures from the base in the lowest PR of the stack | GitHub Actions, to read failed logs. Other checks are reported, not fixed |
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
- **Which skill to use** for each job: `tdd` to build, `code-review` to review, `pr` for PR bodies, `fixing-ci`, `fixing-merge-conflicts` and `fixing-bugs`.
- **How to call GitHub**: `gh api` REST only.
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

flow-state collects no data and sends nothing to any service of its own. It has no MCP servers and fetches nothing from the internet itself.

- **GitHub:** the skills read and write issues, sub-issues, pull requests, comments, check runs, rulesets and repo settings through `gh api` (REST), as the signed-in user. They act only on the repo you work in.
- **git:** the skills make branches, worktrees, commits and pushes. They push with `--force-with-lease` only to slice branches, never to the default branch. They never merge.
- **Your repo's commands:** the skills run the install, lint, typecheck and test commands that your repo defines. These can download packages from the hosts your repo uses.
- **Bundled scripts:** small bash scripts in `plugins/flow-state/skills/*/scripts/`. You can read every line. They make no network calls of their own.
- **Claude Code settings in your repo:** `setting-up-repo` writes `.claude/settings.json` in the target repo, but only after you approve it. It copies the hook scripts to `.claude/hooks/`, and the commit message check to `scripts/check-commit-msg.sh`. It adds:
  - a `SessionStart` hook that runs only the install and hook activation commands you agreed, in cloud sessions only (`CLAUDE_CODE_REMOTE=true`). These commands can download from your package hosts;
  - a `PreToolUse` hook that blocks dangerous git commands: a force push to or deletion of the default branch, `git reset --hard` and `git clean -f`.
- **GitHub settings:** `setting-up-repo` adds a branch ruleset and sets the default workflow token to read-only, each only when you say yes to it. For a new repo, it creates the GitHub repo only after you confirm the owner, name and visibility.

## Feedback

Found a bug, or have an idea? [Open a GitHub issue](https://github.com/kianacox/flow-state/issues). To report a vulnerability, see [SECURITY.md](SECURITY.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- `pr`: the Summary section's visuals and guidance come from [Dex Horthy](https://github.com/dexhorthy)'s [`show-me`](https://github.com/humanlayer/skills/blob/main/plugins/show-me/skills/show-me/SKILL.md) skill in [humanlayer/skills](https://github.com/humanlayer/skills) (MIT). See `plugins/flow-state/skills/pr/CREDITS.md`.
- `WORKER.md` and `implement-spec`'s comment sweep: the worker rules, the proof levels and the comment rules are adapted from [Lauren Tan](https://github.com/poteto)'s [pstack](https://github.com/cursor/plugins/tree/main/pstack) (MIT): `poteto-mode`, `blast-radius`, `no-comments` and the `comment-sicko` agent.
- The other skills are adapted from [Matt Pocock's skills](https://github.com/mattpocock/skills) (MIT).
- The slicing rules in `to-slices` are the author's own.

The licence notices of these projects are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md). flow-state is under the [MIT License](LICENSE).
