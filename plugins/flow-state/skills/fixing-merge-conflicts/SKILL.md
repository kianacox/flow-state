---
name: fixing-merge-conflicts
description: Rebase a PR onto its base, resolve the merge conflicts by the spec's intent, verify, force-push with a lease, and cascade the rebase up the stack. Use when a PR has merge conflicts, when a lower PR of a stack has merged or changed, or when the user asks to fix, resolve or rebase conflicts on a PR.
---

# Fixing merge conflicts

Input: a PR number or URL, and an optional `update`. With no PR, use the PR for the current branch. `update` means: rebase the PR when it is only behind its base, too. The cascade in step 7, `flow-state:fixing-ci` and `flow-state:implement-spec` use it. The caller can also give a worktree path for each PR.

**No PR yet** mode: `flow-state:implement-spec` gives a branch, its base and a worktree, before the branch has a PR. Work in that worktree. Read the intent as in step 1.8, from the branch name. Do step 3 with `origin/<base>` when the base is pushed, else the local base branch. Then do step 4. Push nothing, post no comment, and cascade nothing. Report the resolution table and the reason for each semantic choice to the caller.

Read `${CLAUDE_PLUGIN_ROOT}/TRUST.md` first and follow it. Read "Never silence a check" in `${CLAUDE_PLUGIN_ROOT}/WORKER.md` too, and follow it, also when you are not a subagent.

Use the GitHub REST API through `gh api` only. Do not use `gh pr`, `gh repo`, `gh stack` or GraphQL: cloud sessions reject them.

Always **rebase**; never merge the base into the PR branch. Do the steps in order. Each step ends on its completion criterion.

## 1. Check the PR

Read every fact from GitHub now, also for each PR of the cascade. After a merge, GitHub can have rebased or retargeted a PR in a GitHub stack. Then a local branch, or a SHA from an earlier step, is old. **Fetch** a branch always with `git fetch origin +refs/heads/<ref>:refs/remotes/origin/<ref>`. A plain `git fetch origin <ref>` does not update `origin/<ref>` in a clone of one branch, and an old `origin/<ref>` can lose commits.

1. Get the **repo**: the last two path segments of `git remote get-url origin`, without `.git` (`git@github.com:acme/web.git` gives `acme/web`). Get the **default branch**: `gh api repos/<repo> --jq .default_branch`.
2. With no PR argument, find it: `gh api "repos/<repo>/pulls?head=<owner>:<branch>&state=open" --jq '[.[] | select(.head.repo.full_name == .base.repo.full_name)][0].number // empty'`. When the branch name is empty (a detached checkout) or there is no PR, stop and report it.
3. Get the PR facts:

   ```sh
   gh api repos/<repo>/pulls/<pr> --jq '[.number, .html_url, .head.ref, .head.sha, .base.ref, .mergeable, .mergeable_state, .rebaseable, .head.repo.full_name, .base.repo.full_name, .state, (.stack.number // "none")] | @tsv'
   ```

   The last field is the number of the **GitHub stack** that the PR is in. When it is `none`, but a PR above or below this one is open, do the check in [`references/stack.md`](references/stack.md#a-chain-in-no-github-stack).

   When `mergeable` or `rebaseable` is `null`, GitHub is still computing it. Wait 5 seconds (`sleep 5`) and ask again, up to 5 times.
4. **Stop** when one of these is true:
   - The state is not `open`.
   - The head repo is not the base repo: it is a fork PR.
   - The head ref is the default branch.
   - A ref fails the branch name check in `TRUST.md`.
5. Check whether the **base merged**: a lower PR of the stack has merged, and this PR still targets its branch or still holds its commits. When GitHub has already done the rebase and the retarget, the base has not merged in this sense, and you leave that work as it is. Follow [`references/stack.md`](references/stack.md#base-merged). It gives the **new base** and the **upstream** for the rebase.
6. The PR needs a rebase when one of these is true:
   - it **conflicts**: `mergeable` is `false`, `mergeable_state` is `dirty`, or `rebaseable` is `false`. `mergeable` tests a merge commit only, so a PR can be mergeable and still fail to rebase;
   - its **base merged** (item 5);
   - you have `update`, and it is **behind**: `git merge-base --is-ancestor origin/<base ref> origin/<head ref>` fails after you fetch both branches.

   When none is true: without `update`, report "nothing to do: no conflicts" and stop. With `update`, go to step 7.
7. Record the **old range**: `<old base>..<head sha>`, where `<old base>` is `git merge-base origin/<base ref> <head sha>`. When the base merged, or the PR's base is the branch of another PR, the branch can hold old copies of commits from the PRs below. Then take the **upstream** from [`references/stack.md`](references/stack.md#find-the-upstream), and the old range is `<upstream>..<head sha>`.
8. Read the **intent**. Take the spec and slice numbers from the branch name, `<spec#>-<slice#>-<slug>` (`12-14-add-filter` gives spec `#12`, slice `#14`). When the name has no numbers, take the slice from the `Closes #` line of the PR body, and the spec from the slice's `Part of #` line. Read each issue, with its `## Spec update` comments:

   ```sh
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/read-trusted-issue.sh" <repo> <n>
   ```

   When it exits `1`, take the intent from the commit messages of the PR instead, and say so in the report. Copy each `SKIPPED COMMENT` line into the report.

**Done when:** the PR needs a rebase, and you hold the old range, the rebase target and the intent. Or you stopped with a reason.

## 2. Pick the checkout

Fetch the head branch and the base branch (and the new base, if the base merged). When the caller gave a worktree for this PR, check the **In place** rule there. Then:

- **In place**: the current branch is `<head ref>`, `git status --porcelain` is empty, and `git rev-list --count origin/<head ref>..HEAD` is 0. Fast-forward with `git merge --ff-only origin/<head ref>`. When that fails, use a worktree.
- **Worktree**: in every other case. The current checkout can hold other work, so leave it alone:

  ```sh
  git worktree add --detach ../<repo name>-conflicts-<pr> origin/<head ref>
  ```

  Install the dependencies with the repo's locked install command (find it in CI, the manifest scripts or `AGENTS.md`). A new worktree has none of the repo's installed dependencies, so the pre-commit hooks can skip with no error.

Run `git rev-parse HEAD` in the checkout. It must be `<head sha>` from step 1. When it is not, the branch moved or your fetch is old: do not rebase. Start again from step 1, one time only. When it differs again, stop and report.

**Done when:** the checkout you rebase in is at `<head sha>`, with its dependencies installed.

## 3. Rebase

```sh
git rebase origin/<base ref>
```

With an **upstream** from step 1.7, replay only the commits after it: `git rebase --onto origin/<base ref or new base> <upstream>`.

During a rebase, `--ours` is the **base** side and `--theirs` is the PR commit being replayed.

Sort each conflict hunk into one **kind**, and resolve it:

- **Mechanical**: both sides add imports or entries, formatting, moved or renamed code, or one side's change does not touch the other's. Keep both sides.
- **Semantic**: both sides changed the same logic or behaviour in different ways. Resolve it by the **intent** from step 1.8. Read both commit messages. Keep what the base side does, unless the spec or slice says this slice changes that behaviour. Make the result do what the slice's "User sees" says. Write down one sentence of reason for each semantic choice: the report needs it.
- **Lockfile** (the file the package manager writes to pin versions, for example `Cargo.lock`, `uv.lock`, `go.sum`, `Gemfile.lock` or `package-lock.json`): never merge it by hand. Take the base side (`git checkout --ours <lockfile>`; in a rebase, "ours" is the base). Finish resolving the manifest it belongs to. Then regenerate the lockfile with the repo's install command (find it in CI, the manifest scripts or `AGENTS.md`), and stage it.

After each commit's conflicts are resolved, `git add` the files, then `git rebase --continue`. Keep a list of every conflicted file, its kind, how you resolved it, and the reason for each semantic choice.

**Done when:** the rebase is complete, `git status` is clean, and `git diff --check` reports no conflict markers.

## 4. Verify

1. Find the lint, typecheck and test commands the CI jobs run (in `.github/workflows/`).
2. Run lint and typecheck, and the tests for the files the PR changes, in the checkout.
3. For each failure, check the base: run the same command in a detached worktree of `origin/<base ref>`.
   - It passes on the base: the resolution caused it. Fix it. Amend the commit that introduced the conflict, or add a fix commit on top.
   - It fails on the base too: record it for the report and leave it. `flow-state:fixing-ci` fixes it as a Base failure.

**Done when:** every command passes, or each failure left also fails on the base, and you show the output.

## 5. Push

1. Read the PR again: `gh api repos/<repo>/pulls/<pr> --jq '[.state, .head.sha, .base.ref] | @tsv'`. When a value differs from step 1, push nothing. GitHub or a person changed the PR while you worked. Start again from step 1 in a new worktree, one time only. When it differs again, stop and report.
2. Compare the commits before and after: `git range-diff <old range> origin/<base ref or new base>..HEAD`. A line with `<` is an old commit with no partner. For each one, look for its author date and title (`git log -1 --format='%at %s' <sha>`) in `git log --format='%at %s' origin/<base ref or new base>..HEAD`, and for `- <sha>` in the output of `git cherry origin/<base ref or new base> <head sha>`. When neither shows it, the rebase lost the commit: push nothing, stop, and report the commit and the worktree.
3. Push. This works on a PR in a GitHub stack, and the PR stays in it:

   ```sh
   git push --force-with-lease=<head ref>:<head sha> origin HEAD:<head ref>
   ```

   `<head sha>` is the SHA from step 1, so the push fails when someone pushed to the branch since then. When the push fails, stop and report. Do not retry.
4. When the base merged and the new base differs from the PR's base, retarget the PR with [`references/stack.md`](references/stack.md#retarget). Do this only after the push, so that a failed push never leaves a GitHub stack taken apart.

The **diff note** comes from the `git range-diff` output of item 2:

- `Diff unchanged.` when every line of the output pairs two commits with `=`.
- Otherwise `Diff changed in: <files>`, with the files under the `## <path> ##` headers in the output.

**Done when:** the push succeeds, `git rev-parse HEAD` equals `git rev-parse origin/<head ref>` after a fetch, the base is correct, and you have the diff note. A PR that was in a GitHub stack is still in one (`.stack.number` of the PR), or you hold the script line that says why not.

## 6. Comment on the PR

Write the comment to a file in your scratchpad and post it with `gh api repos/<repo>/issues/<pr>/comments -F body=@<file>`:

```markdown
Rebased onto `<base>` and resolved merge conflicts. <diff note>

| File | Kind | Resolution |
|---|---|---|
| `src/filters/apply.ts` | **Semantic** | Kept the base's new empty-list guard and the slice's new filter argument |
| `<lockfile>` | Lockfile | Regenerated |

**Why the semantic choices:**
- `src/filters/apply.ts`: spec #12 says an empty filter shows every item, so the guard stays.
```

Make semantic rows bold so reviewers check them first. When the rebase had no conflicts, post one line: `Rebased onto <base>. <diff note>`.

When you dropped old copies by date and title ([`references/stack.md`](references/stack.md#find-the-upstream), item 2), add a line for each one: `Dropped <sha> <title>: it belongs to #<pr>.` Then a wrong drop can be found and undone.

**Done when:** the comment is posted.

## 7. Cascade up the stack

Find the open PRs whose base is this PR's branch:

```sh
gh api "repos/<repo>/pulls?base=<head ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'
```

The filter leaves out fork PRs: a fork branch named `main` must never make you push to `main`. For each one, do steps 1 to 7 of this skill with `update`.

The branch above still holds the old commits of the PR below. Step 1.7 finds the upstream that leaves them out. When you rebased the PR below in this run, use the head SHA that it had in its own step 1 as the **lower SHA** there. A run that starts again after a stop has no lower SHA, and still finds the upstream.

Each one walks to the PRs above it in turn, so the whole stack above this PR gets rebased. Pick the checkout for each PR as step 2 says: the caller's worktree for that PR, or a new worktree.

**Done when:** every open PR above this one is rebased, pushed and commented on, or has a recorded reason why not.

## 8. Report

Show the user:

- each PR you rebased: its new head SHA, its diff note, and its resolution table;
- the reason for each semantic choice;
- failures that also fail on the base;
- each PR you could not rebase, with the reason;
- each commit you dropped by date and title, with its SHA;
- each chain of open PRs that is in no GitHub stack, with the command that links it;
- each GitHub stack that has a new number, and each `KEPT`, `FAILED` or `UNKNOWN` line of the retarget, with what [`references/stack.md`](references/stack.md#retarget) says to tell the user.

Remove each worktree you made with `git worktree remove <path>`. Keep it when a step failed, and give its path.

**Done when:** the report is shown, and each worktree is removed or its path is given.
