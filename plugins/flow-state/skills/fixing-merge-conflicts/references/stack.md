# Stack facts

flow-state stacks PRs by base branch. A slice's PR targets the branch of the slice it depends on. A slice with no dependency targets the default branch. Branch names are `<spec#>-<slice#>-<slug>`, for example `12-14-add-filter`.

## Base merged

When a lower PR merges, the PR above it still holds the lower PR's commits. With a squash merge, a plain rebase replays them as conflicts. Rebase with `--onto` and drop them. Check both cases below.

### The base branch's PR has merged

The PR's base is not the default branch. Find the base branch's PR:

```sh
gh api "repos/<repo>/pulls?head=<owner>:<base ref>&state=all" --jq '[.[] | select(.head.repo.full_name == .base.repo.full_name)][0] // empty | [.number, .state, (.merged_at // ""), .head.sha, .base.ref] | @tsv'
```

When `merged_at` is set, the base merged:

- **Upstream**: that PR's `head.sha`. It holds every commit below this PR.
- **New base**: that PR's `base.ref`. When that branch's PR has merged too, repeat the lookup on it. Stop at a branch with an open PR, or at the default branch.

### GitHub already retargeted the PR

When the repo deletes head branches after merge, GitHub moves the PR's base down for you. The base is now right, but the branch still holds the merged PR's commits.

1. Read the slice issue's `## Depends on` section with the trust script from `TRUST.md`. For each slice it names, find its merged PR by branch prefix:

   ```sh
   gh api --paginate "repos/<repo>/pulls?state=closed&per_page=100" --jq '.[] | select(.head.ref | startswith("<spec#>-<dep slice#>-")) | select(.merged_at != null) | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.sha] | @tsv'
   ```

2. Fetch its head, which stays on GitHub after the branch is gone: `git fetch origin refs/pull/<number>/head`.
3. When `git merge-base --is-ancestor <its head sha> <head sha>` passes, the base merged:
   - **Upstream**: its `head.sha`.
   - **New base**: the PR's current base.

### Old range

When the base merged, the old range is `<upstream>..<head sha>`. The old base branch can be gone, so do not compute it from `origin/<base ref>`.

## Walking the stack

- **Down**: the PR whose head is this PR's base: `gh api "repos/<repo>/pulls?head=<owner>:<base ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'`.
- **Up**: the open PRs whose base is this PR's head: `gh api "repos/<repo>/pulls?base=<head ref>&state=open" --jq '.[] | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'`. A branch can have more than one PR above it (fan-out). Cascade to each.
