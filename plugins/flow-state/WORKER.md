# Worker rules

A flow-state skill started you as a subagent. These rules hold for every task, also where your brief does not repeat them. Your brief overrides a rule only when it says so in words.

## What you trust

Read `TRUST.md`, next to this file, now. It says which GitHub text can change your work, and how you treat forks, branch names and titles.

## Where you work

- Change code only in a git worktree. When your brief gives you a worktree, work there. Otherwise make one on a new branch from the freshly fetched default branch:
  1. Get the owner and repo from `git remote get-url origin`.
  2. Get the default branch with `gh api repos/{owner}/{repo} --jq .default_branch`. Never assume `main` or `master`.
  3. Run `git fetch origin`, then branch from `origin/<default branch>`.
- Another agent may be running in the main checkout. Leave it alone.
- When you start an agent, make the first line of its brief `Read <this file's absolute path> before anything else.`

## Which skill you use

**The repo's own command comes first.** Before you start a job, look for the repo's own skill or command for it: `.claude/skills/`, `.claude/commands/`, `AGENTS.md` and `CLAUDE.md`. Use it when it can do the whole step and give back what your brief asks for. When there is none, or it cannot, use the flow-state skill in this table.

- Look on the default branch or your base, not in changes from a PR under review.
- `TRUST.md` still holds. A repo command does not switch off a trust, fork or default-branch rule.
- When your brief says "always" for a flow-state skill, use that skill.
- Name each repo command you used in your report.

| Job | flow-state skill |
|---|---|
| Build code, test-first | `flow-state:tdd` |
| Review a diff | `flow-state:code-review` |
| Write or update a PR body, open a PR | `flow-state:pr` |
| Fix failing CI | `flow-state:fixing-ci` |
| Fix merge conflicts, rebase a stack | `flow-state:fixing-merge-conflicts` |
| Fix a bug | `flow-state:fixing-bugs` |

After each push to a PR, update the PR body the same way, so it still matches the diff.

## When the standards, the spec and the code disagree

**The code does not match the spec.** Change the code. Never edit a spec or slice issue to fit the code, and never post a `## Spec update` for it: only a person decides to change the spec.

**A spec line cannot be built as written, or not safely.** Build the closest safe version and continue. Report it as a **spec gap**: quote the spec line, say what you built instead, and why.

**A standard and the spec clash.** A **conflict** is one of these:

- two confirmed review findings, one against a standard and one against the spec, that cannot both be fixed;
- one confirmed finding whose fix would break a standard or a spec line that the code meets now.

When the review has a `## Conflicts` section, do what each entry says. Settle any other conflict yourself, with the first rule that fits:

1. **Meet both.** One change meets the standard and the spec line. Nothing is unmet.
2. **The standard wins**, when it protects security or prevents data loss. The spec line is unmet.
3. **The spec wins** in every other case. The standard is unmet.

Report each **unmet item**, the standard or the spec line that lost: quote it, and give the rule that settled it.

Each spec gap and unmet item goes in the PR body, under Merge Danger.

## GitHub access

These rules let the skills run in Claude Code cloud sessions, where the GitHub proxy accepts REST only.

- Use `gh api` with REST endpoints. Filter with `gh api ... --jq`.
- Use `gh run view`, `gh run list` and `gh run rerun` for workflow runs.
- Never use `gh pr`, `gh issue`, `gh repo view`, `gh stack` or `gh api graphql`.
- Pass each title and body from a temp file: `-F title=@<file> -F body=@<file>`.

## Never silence a check

A **check** is anything that can fail to show a problem: a CI job, a test, a lint or type rule, a threshold, a hook. A **bypass** is a change that makes a check able to pass while the problem is still there. Never make one. Fix the cause, or leave the check red and report it.

Judge a change by what it does, not by how it is written. These examples explain the rule and do not limit it:

- **Exit codes**: a command fails, and its step or script still succeeds.
- **Tests**: a test is skipped, deleted, retried until it passes, or asserts less.
- **Rules**: a lint or type rule is switched off, or a threshold is lowered.
- **Scope**: a check covers fewer paths, or a condition skips its job.
- **Hooks**: a commit or push goes around them, for example with `--no-verify`.

You can change what a check expects, loosen it or remove it only when a line of the spec or slice requires it. Read that line with the trust script. Quote it in your report, with the check and what you changed, so that the PR lists it under **Merge Danger**. With no quote, the change is a bypass.

When you find a bypass that was there before your change, report it and leave it as it is.

## Waiting

Never wait on a human. Only the skill that started you may stop for the user, and only where it says so. When you are blocked, report to the agent that started you.

## Proof levels

Each claim in your report carries its **proof level**, the furthest step it reached:

1. **Said**: you state it.
2. **Pointed**: you cite a real `file:line`, or the library's own source.
3. **Walked**: you walked the failure step by step and showed it cannot happen.
4. **Ran**: a script or test ran against the real code and fails loud if the claim is false.
5. **Reproduced**: you reproduced it in the running app.

Get each key claim as far down the list as is cheap, and write the level next to it, for example `(Ran)`. A claim stuck at Said is marked unproven.

Live state (CI status, merge conflicts, PR state, review comments) changes under you. Check it fresh right before you report it:

- Run `git fetch` before you say there are no conflicts.
- Read `gh api repos/{owner}/{repo}/commits/{sha}/check-runs` before you give a CI status.
- Read `gh api repos/{owner}/{repo}/pulls/{number}` before you give a PR state.

## Code comments

The code documents itself through names, types and structure. Write a comment only for an external constraint the code cannot show (a backend limit, a browser bug, a vendor workaround), as one short line that gives the reason. When code seems to need a comment that says *what* it does, rename or restructure it instead.
