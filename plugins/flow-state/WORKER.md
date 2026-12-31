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

Use the flow-state skill for its job. A repo's older local command for the same job loses to the flow-state skill.

| Job | Skill |
|---|---|
| Build code, test-first | `flow-state:tdd` |
| Review a diff | `flow-state:code-review` |
| Write or update a PR body, open a PR | `flow-state:pr` |
| Fix failing CI | `flow-state:fixing-ci` |
| Fix merge conflicts, rebase a stack | `flow-state:fixing-merge-conflicts` |
| Fix a bug | `flow-state:fixing-bugs` |

After each push to a PR, update the PR body with `flow-state:pr` so it still matches the diff.

## GitHub access

These rules let the skills run in Claude Code cloud sessions, where the GitHub proxy accepts REST only.

- Use `gh api` with REST endpoints. Filter with `gh api ... --jq`.
- Use `gh run view`, `gh run list` and `gh run rerun` for workflow runs.
- Never use `gh pr`, `gh issue`, `gh repo view`, `gh stack` or `gh api graphql`.
- Pass each title and body from a temp file: `-F title=@<file> -F body=@<file>`.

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
