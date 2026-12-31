# Stack facts

flow-state stacks PRs by base branch. A slice's PR targets the branch of the slice it depends on. A slice with no dependency targets the default branch. Branch names are `<spec#>-<slice#>-<slug>`, for example `12-14-add-filter`.

## Base merged

When a lower PR merges, the PR above it still holds the lower PR's commits. With a squash merge, a plain rebase replays them as conflicts. Rebase with `--onto` and drop them.

**In a GitHub stack, GitHub does this work itself.** After a merge it rebases the PRs above and points the next one at the default branch. When the PR is in a GitHub stack and its base branch's PR has merged, GitHub can still be busy. Read the PR again every 10 seconds, for up to 1 minute, until its base changes. Then do step 1 of the skill again from item 3 with the new facts. When the base does not change, do the work here.

Fetch the base branch and the head branch first. A merged base branch can be gone; then fetch the head ref only. Check both cases below.

### The base branch's PR has merged

The PR's base is not the default branch. Find the base branch's PR:

```sh
gh api "repos/<repo>/pulls?head=<owner>:<base ref>&state=all" --jq '[.[] | select(.head.repo.full_name == .base.repo.full_name)][0] // empty | [.number, .state, (.merged_at // ""), .head.sha, .base.ref] | @tsv'
```

When `merged_at` is set, the base merged:

- **Upstream**: [find the upstream](#find-the-upstream), with that PR as the PR below.
- **New base**: that PR's `base.ref`. When that branch's PR has merged too, repeat the lookup on it. Stop at a branch with an open PR, or at the default branch.

### GitHub already retargeted the PR

When the repo deletes head branches after merge, GitHub moves the PR's base down for you. The base is now right, but the branch still holds the merged PR's commits.

1. When the PR is in a GitHub stack, take the nearest merged PR below it from the stack. The list goes from bottom to top:

   ```sh
   gh api repos/<repo>/stacks/<stack number> --jq '.pull_requests[] | [.number, .head.sha, (.merged_at // "")] | @tsv'
   ```

   When there is none, read the slice issue's `## Depends on` section with the trust script from `TRUST.md`. For each slice it names, find its merged PR by branch prefix:

   ```sh
   gh api --paginate "repos/<repo>/pulls?state=closed&per_page=100" --jq '.[] | select(.head.ref | startswith("<spec#>-<dep slice#>-")) | select(.merged_at != null) | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.sha] | @tsv'
   ```

2. [Find the upstream](#find-the-upstream), with that PR as the PR below.
3. Run `git merge-base --is-ancestor <upstream> origin/<base ref>`. When it passes, the branch holds no old commits: GitHub or an earlier run has dropped them, or the base holds them. The base has not merged in this sense, and there is nothing to undo. When it fails, the base merged, and the **new base** is the PR's current base.

## Find the upstream

The **upstream** is the commit just below the first commit that this PR owns. `git rebase --onto <base> <upstream>` replays only what comes after it. Too low an upstream costs a conflict. Too high an upstream loses a commit. When in doubt, stop.

The **lower SHA** is the head SHA that the PR below had before you rebased it in this run, or the head SHA of the PR below when it has merged. A merged PR's head stays on GitHub: `git fetch origin refs/pull/<number>/head`. With neither, there is no lower SHA.

1. When there is a lower SHA and `git merge-base --is-ancestor <lower sha> <head sha>` passes, the upstream is the lower SHA. Done.
2. Otherwise, a branch was rebased since. List what this branch adds, oldest first, with dates in UTC. Leave out `<lower sha>` when there is none:

   ```sh
   TZ=UTC0 git log --reverse --topo-order --date=format-local:%Y-%m-%dT%H:%M:%SZ --format='%H %ad %s' <head sha> --not origin/<base ref or new base> <lower sha>
   ```

   List the commits of the PR below, open or merged, and of each merged PR below that one. Find those as "GitHub already retargeted the PR", item 1, says:

   ```sh
   gh api --paginate "repos/<repo>/pulls/<number>/commits?per_page=100" --jq '.[].commit | [.author.date, (.message | split("\n")[0])] | @tsv'
   ```

   A rebase keeps the author date and the title. A commit is an **old copy** when both are equal. Each commit of a lower PR matches one commit only.

   Go through this branch's list from the top:
   - The old copies before the first other commit are the ones to drop. The first other commit is the first commit that this PR owns. The upstream is its parent: `git rev-parse <first own commit>^`.
   - The first commit is not an old copy: drop nothing. The upstream is still its parent.
   - **An old copy comes after an own commit:** stop. Rebase and push nothing. Report both commits: a person must say which ones to keep.
   - The list is empty: the upstream is `git merge-base origin/<base ref or new base> <head sha>`.
   - Every commit is an old copy: stop and report that this PR has no commits of its own.

## Retarget

GitHub refuses a new base for a PR in a GitHub stack. The script takes the stack apart, changes the base, and links the PRs again. It also works for a PR in no stack. `${CLAUDE_PLUGIN_ROOT}` is three folders above the folder of this file; write the path out in full:

```sh
bash "${CLAUDE_PLUGIN_ROOT}/scripts/retarget-pr.sh" <repo> <pr> <new base>
```

It checks the PR, the new base and the stack before it changes anything. When GitHub refuses the new base, it puts the old stack back. Never take a stack apart by hand. The script prints:

- `WAS STACK 12: #8 #9`: the PRs of the stack, before the script took it apart.
- `BASE #8: main`: the PR has the new base.
- `KEPT #8: <reason>`: the PR still has its old base.
- `STACK 13: #8 #9`: the PRs are in this GitHub stack now. The new number is normal.
- `FAILED #8 #9: <reason>`: the PRs are not linked any more.
- `UNKNOWN #8 #9: <reason>`: nobody knows if the PRs are linked. Never treat them as not linked.

Exit codes:

- `0`: the base is right, and the stack is back.
- `1`: the base did not change, and the stack is as it was. Try once more, then report it. The user must not merge this PR until its base is right: its code would not reach the default branch.
- `2`: the stack is not back. When a `KEPT` line was printed, run the retarget once more first: the link script refuses a chain whose bottom base is wrong. Then run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/link-prs-as-stack.sh" <repo> <the PR numbers after WAS STACK>` once. When a `FAILED` or `UNKNOWN` line is left, go on with the skill, and tell the user:
  - which PRs were linked, and the reason;
  - for `FAILED`: open one of the PRs on GitHub, select the stack banner, check the PRs in the preview, and confirm. Until then, retarget the next PR to the default branch before each merge;
  - for `UNKNOWN`: look for a stack on the page of each PR before a merge. Merging the top PR of a GitHub stack lands the whole stack.
- `3`: wrong arguments.

### A chain in no GitHub stack

A run that was killed between the unstack and the link leaves the PRs in no GitHub stack, and nothing on GitHub shows it. So check each PR whose stack number is `none`: walk the stack down and up, as below. When two or more open PRs form a chain, and none of them is in a GitHub stack, name them in the report, also when there is nothing to rebase. Say that no GitHub stack links them, and that an earlier run can be the cause. Give the command:

```sh
bash "${CLAUDE_PLUGIN_ROOT}/scripts/link-prs-as-stack.sh" <repo> <pr number> <pr number> ...
```

Do not run it yourself, unless this run printed a `WAS STACK` line for these PRs: a person can have chosen no GitHub stack.

## Walking the stack

- **Down**: the PR whose head is this PR's base: `gh api "repos/<repo>/pulls?head=<owner>:<base ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'`.
- **Up**: the open PRs whose base is this PR's head: `gh api "repos/<repo>/pulls?base=<head ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'`. A branch can have more than one PR above it (fan-out). Cascade to each.
