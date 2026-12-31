# Fix Base failures

Step 3 of `fixing-ci`. A **Base** failure comes from below this PR. Fix it once, in the lowest PR that has it, so every PR above it gets the fix by rebase. Never commit to the default branch.

## 1. Walk down the stack

GitHub changes the PRs of a GitHub stack after a merge: it rebases their branches and retargets the next PR. So take each branch, base and SHA from GitHub now, not from an earlier step or a local branch. A clone of one branch does not update `origin/<ref>` on `git fetch origin <ref>`. So fetch each branch with `git fetch origin +refs/heads/<ref>:refs/remotes/origin/<ref>`.

Start at this PR: read it again with the call in `fixing-ci` step 1.4. While the PR's base is not the default branch, find the PR whose head is that base:

```sh
gh api "repos/<repo>/pulls?head=<owner>:<base ref>&state=open" --jq '[.[] | select(.head.repo.full_name == .base.repo.full_name)][0] // empty | [.number, .head.ref, .head.sha, .base.ref] | @tsv'
```

Check each branch name against `TRUST.md`. Record each PR you find. The list from the bottom up is the **chain**. Its first entry is the **bottom PR**, whose base is the default branch.

When a base has no open PR (the lower PR merged), call the Skill tool with `flow-state:fixing-merge-conflicts` on the PR that targets it. It waits for GitHub when GitHub does that work itself. Otherwise it retargets and rebases the PR. Then start `fixing-ci` again from step 1, because the head SHA changed.

**Done when:** you hold the chain from the bottom PR up to this PR.

## 2. Find the fix PR

Check the failing check on each PR of the chain, from the bottom up:

```sh
gh api repos/<repo>/commits/<head sha>/check-runs --jq '.check_runs[] | [.name, .conclusion] | @tsv'
```

The **fix PR** is the lowest PR where the check fails the same way (read its log as in `fixing-ci` step 2).

When the check fails on the bottom PR, check the default branch tip too (`commits/<default branch>/check-runs`):

- It fails there too: the fix PR is the bottom PR.
- It passes there, and the bottom PR already holds the default branch tip or its own diff causes the failure: the bottom PR broke the check. The fix PR is the bottom PR.
- It passes there, and the bottom PR is behind and its diff does not cause the failure: the default branch already holds a fix. Make no commit. Go to section 5 with the bottom PR.

**Done when:** you hold the fix PR, or you know the default branch already holds the fix.

## 3. Fix it in the fix PR

1. Make a worktree of the fix PR's branch, and install the dependencies as in `fixing-ci` step 4:

   ```sh
   git fetch origin +refs/heads/<fix head ref>:refs/remotes/origin/<fix head ref>
   git worktree add --detach ../<repo name>-ci-<fix pr> origin/<fix head ref>
   ```

   Record the **start SHA** as in `fixing-ci` step 4.

2. Run the CI command and see it fail the same way. Fix the cause as in `fixing-ci` step 5. Run the command again until it passes.
3. Commit the fix on its own: `fix(ci): <what you fixed>`. The body names the check and the cause, and says it came from the base. Never use `--no-verify`.
4. Check the fix with [`check-the-fix.md`](check-the-fix.md), with `origin/<fix head ref>` as the start of the diff. When the fix is **pending**, stop here and keep the worktree. When no commit is left, remove the worktree, skip sections 4 and 5, and go back to `fixing-ci`.
5. Read the fix PR again: `gh api repos/<repo>/pulls/<fix pr> --jq '[.state, .merged_at] | @tsv'`. When it is not open, do not push: a push to a merged branch never reaches the default branch. Start again from section 1. In the new fix PR's worktree, use `git cherry-pick <start SHA>..<your last commit>` in place of items 2 and 3, run the CI command, and go on from item 4. When no open PR is left in the chain, record the failure for **Not fixed**, with the commits and the path of their worktree.
6. Push as in `fixing-ci` step 6, items 3 and 4, with `<fix head ref>` as the head ref. This works on a PR in a GitHub stack, and the PR stays in it.

**Done when:** the fix is judged "fixed" and `git log origin/<fix head ref> -1` shows the `fix(ci):` commit, or the failure is recorded for **Not fixed**, or the fix is pending.

## 4. List it under Merge Danger

Reviewers of the fix PR must see a change that is not part of its slice.

1. Write the fix PR's body to a file in your scratchpad: `gh api repos/<repo>/pulls/<fix pr> --jq .body > <file>`.
2. Under `## Merge Danger`, add one line:

   ```markdown
   **Base CI fix:** <short sha> `fix(ci): <what>`. Fixes `<check>`, which failed on `<each branch where it failed>`.
   ```

   When the body has no `## Merge Danger` section, add the section with this line. When the fix changes, loosens or removes a check, add the **Changed check** line of `flow-state:pr` too.
3. Update the body: `gh api -X PATCH repos/<repo>/pulls/<fix pr> -F body=@<file>`.

**Done when:** the fix PR's body shows the line, and a **Changed check** line for each check the fix changes, loosens or removes.

## 5. Bring the PRs above it up to date

Call the Skill tool with `flow-state:fixing-merge-conflicts` with `<fix pr> update`. In `update` mode it rebases the PR when it is behind its base, then rebases every open PR above it in the stack and pushes each one. PRs in a GitHub stack stay in it.

**Done when:** `fixing-merge-conflicts` reports every PR above the fix PR rebased and pushed. Copy each `FAILED` or `UNKNOWN` line about a GitHub stack into your report. Then go back to `fixing-ci`.
