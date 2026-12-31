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

- **Upstream**: that PR's `head.sha`. It holds every commit below this PR. Fetch it with `git fetch origin refs/pull/<number>/head`. When `git merge-base --is-ancestor <its head sha> <head sha>` fails, one of the branches was rebased since. Then use the [upstream after a rebase](#upstream-after-a-rebase).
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

2. Fetch its head, which stays on GitHub after the branch is gone: `git fetch origin refs/pull/<number>/head`.
3. The base merged when both are true. Otherwise GitHub, or an earlier run, has already dropped the commits, and there is nothing to undo or repeat.
   - `git merge-base --is-ancestor <its head sha> <head sha>` passes: the branch still holds the merged commits.
   - `git merge-base --is-ancestor <its head sha> origin/<base ref>` fails: the base does not hold those same commits. It passes after a merge commit, and then a normal rebase is enough.

   Then use:
   - **Upstream**: its `head.sha`.
   - **New base**: the PR's current base.

### Upstream after a rebase

List what the branch adds to the new base: `git log --reverse --format='%H %aI %s' origin/<new base>..<head sha>`. Compare it with the commits of the merged PR: `gh api --paginate repos/<repo>/pulls/<number>/commits --jq '.[].commit | [.author.date, (.message | split("\n")[0])] | @tsv'`. A rebase keeps the author date and the title.

- **The list holds commits of the merged PR:** the upstream is the last of them.
- **It holds none:** the branch is already clean. The upstream is `git merge-base origin/<new base> <head sha>`. Often only the retarget is left to do.

### Old range

When the base merged, the old range is `<upstream>..<head sha>`. The old base branch can be gone, so do not compute it from `origin/<base ref>`.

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
- `2`: the stack is not back. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/link-prs-as-stack.sh" <repo> <the PR numbers after WAS STACK>` once. When a `KEPT` line was printed too, run the retarget once more after it. When a `FAILED` or `UNKNOWN` line is left, go on with the skill, and tell the user:
  - which PRs were linked, and the reason;
  - for `FAILED`: open one of the PRs on GitHub, select the stack banner, check the PRs in the preview, and confirm. Until then, retarget the next PR to the default branch before each merge;
  - for `UNKNOWN`: look for a stack on the page of each PR before a merge. Merging the top PR of a GitHub stack lands the whole stack.
- `3`: wrong arguments.

## Walking the stack

- **Down**: the PR whose head is this PR's base: `gh api "repos/<repo>/pulls?head=<owner>:<base ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'`.
- **Up**: the open PRs whose base is this PR's head: `gh api "repos/<repo>/pulls?base=<head ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'`. A branch can have more than one PR above it (fan-out). Cascade to each.
