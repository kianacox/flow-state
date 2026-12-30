# Publish the slices

Run these steps only after the user approves the plan. Use `gh api` REST calls only. Get `{owner}/{repo}` from the last two path parts of `git remote get-url origin`, without `.git`. `{spec}` is the spec issue number.

Pass every id with `-F`, never `-f`. `-F` sends a number; `-f` sends a string, and GitHub rejects a string id.

## 1. Check for earlier slices

`gh api repos/{owner}/{repo}/issues/{spec}/sub_issues --jq '.[] | "\(.number) \(.title)"'`

When the spec already has sub-issues, stop. Show them to the user and ask whether to add to them or replace them. End the turn and wait. Never create a second set.

## 2. Ensure the label

`gh api repos/{owner}/{repo}/labels -f name=slice -f color=fbca04 -f description="Shippable slice of a spec"`

A 422 `already_exists` error means the label is there. Go on.

## 3. Create each slice

Work through the slices in plan order, so that each slice's dependencies exist before it. For each slice:

1. Write the body and the title into two temp files outside the repo. Use the [slice body](#slice-body) template.
2. Create the issue. The title is the Slice column:
   `gh api repos/{owner}/{repo}/issues -F title=@<title file> -F body=@<file> -f 'labels[]=slice' --jq '"\(.number) \(.id)"'`
   Record both values. The **number** goes in paths and text. The **id** goes in request bodies.
3. Add it to the spec as a sub-issue:
   `gh api repos/{owner}/{repo}/issues/{spec}/sub_issues -F sub_issue_id=<slice id>`
4. Add one "blocked by" dependency for each slice it depends on:
   `gh api repos/{owner}/{repo}/issues/<slice number>/dependencies/blocked_by -F issue_id=<blocking slice id>`

When a slice depends on another issue in the same repo, block it on that issue too. Get the issue id with `gh api repos/{owner}/{repo}/issues/<n> --jq .id`. Write a dependency outside the repo in the body only.

Make the calls one at a time. Fast bursts of dependency calls can trigger GitHub's secondary rate limit.

## 4. Verify

- `gh api repos/{owner}/{repo}/issues/{spec}/sub_issues --jq '.[].number'` lists every slice, in plan order.
- `gh api repos/{owner}/{repo}/issues/<slice number>/dependencies/blocked_by --jq '.[].number'` lists each slice's blockers.

Fix any gap before you go on.

## 5. Comment on the spec

Post a short comment that lists the slices in order:

`gh api repos/{owner}/{repo}/issues/{spec}/comments -F body=@<file>`

```
## Slice plan

1. #13 Status badges on product tiles
2. #14 "In stock" filter (blocked by #13)
3. #15 Sold-out badge (blocked by #14)
```

## Slice body

```
Part of #<spec>

## User sees
<Nothing / Flagged / Live>

## Depends on
<#13, #14, or Nothing>

## Proof
<The test that shows it works>

## Rollback
<Revert / Flag off>
```

When a slice is over a size signal and cannot split, add a `## Size` section that says why.
