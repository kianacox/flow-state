# Open the PR

The **Open it** path of `pr`: from a branch with commits to an open PR with the `pr` body. Use the GitHub REST API through `gh api` only. Do not use `gh pr`, `gh repo` or GraphQL: cloud sessions reject them.

## 1. Find the repo and the issues

1. Get the **repo**: the last two path segments of `git remote get-url origin`, without `.git`. `https://github.com/acme/web.git` and `git@github.com:acme/web.git` both give `acme/web`. The **owner** is its first part.
2. Get the **default branch**: `gh api repos/<repo> --jq .default_branch`.
3. Get the slice and spec numbers. Take the slice from the argument (`14` or `#14`). Else take both from the branch name, `<spec#>-<slice#>-<slug>`: `12-14-add-filter` gives spec `#12` and slice `#14`. With neither, write the body with no issue lines.
4. Read the slice issue: run the trust script from `TRUST.md` on it. Take its **User sees**, **Depends on** and **Rollback** sections. When the branch name gave no spec, take it from the slice body's `Part of #` line. When the script exits `1`, use nothing from the issue, and say so in the report.

**Done when:** you hold the repo, the default branch, and the slice and spec numbers or the knowledge that there are none.

## 2. Find the base

1. When the branch name is empty (a detached checkout), stop and report it. Find an open PR for this branch: `gh api "repos/<repo>/pulls?head=<owner>:<branch>&state=open" --jq '[.[] | select(.head.repo.full_name == .base.repo.full_name)][0] // empty | [.number, .base.ref, .html_url] | @tsv'`. When there is one, its base is the **base**, and step 5 updates it.
2. Else take the base the user names.
3. Else take it from **Depends on**. For each slice it names, find its open PR by branch prefix:

   ```sh
   gh api --paginate "repos/<repo>/pulls?state=open&per_page=100" --jq '.[] | select(.head.ref | startswith("<spec#>-<dep slice#>-")) | select(.head.repo.full_name == .base.repo.full_name) | [.number, .head.ref] | @tsv'
   ```

   The base is that PR's branch. When it depends on more than one open slice, use the branch of the slice built last, and say so in the report.
4. Else the base is the default branch. This covers a slice with no dependency, and one whose dependency has merged.

**Done when:** you hold the base, and the base PR's number when the base is not the default branch.

## 3. Check the branch

1. `git fetch -q origin <base>`, then compare against `origin/<base>`, never the local base: `git log origin/<base>..HEAD --oneline` and `git diff origin/<base>...HEAD --stat`.
2. When the branch is the base, or has no commits ahead, stop and report that there is nothing to open.
3. When `git status --porcelain` shows changes, stop. End your turn and ask the user whether they belong in the PR.

**Done when:** the branch has commits ahead of `origin/<base>` and a clean status.

## 4. Write the body

Write it with `SKILL.md` to a file in your scratchpad. With an open PR, read its current body (`gh api repos/<repo>/pulls/<number> --jq .body`) and keep its local-tests line and its `**Base CI fix:**`, `**Changed check:**`, `**Unmet standard:**`, `**Unmet spec line:**` and `**Spec gap:**` lines, as `SKILL.md` says.

Write a title too: a conventional commit (`feat: filter the item list by tag`), drawn from the commits and the slice title. Put it in its own file.

**Done when:** the body file has every section of the template, and you have a title.

## 5. Push, then create or update the PR

1. Push. When the upstream is not `origin/<branch>` (`git rev-parse --abbrev-ref @{u}` fails, or names the base), run `git push -u origin <branch>`. Otherwise run `git push`.
2. Pass the body from the file with `-F body=@<file>`; a body inline in the command mangles Markdown.
   - **No open PR**: create it.

     ```sh
     gh api repos/<repo>/pulls -F title=@<title file> -f head=<branch> -f base=<base> -F body=@<file> --jq .html_url
     ```

   - **Open PR**: update its body. Open no second PR.

     ```sh
     gh api -X PATCH repos/<repo>/pulls/<number> -F body=@<file> --jq .html_url
     ```

**Done when:** the PR URL is printed, and its body is the body file.

## 6. Report

- The PR URL, and whether you created or updated it.
- The base, and why: the open PR's base, the user's choice, the dependency's PR, or the default branch.
