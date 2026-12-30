---
name: to-slices
description: Break a spec issue into shippable slices, get the user's approval, then create one sub-issue per slice with "blocked by" dependencies. Use when the user wants a spec split into slices, PRs or tickets, or asks how to deliver a spec in steps.
---

# To Slices

Break the spec into **slices**: thin vertical cuts that each go to production alone, one PR each. Show the plan, wait for the user's approval, then publish each slice as a sub-issue of the spec.

The argument is the spec issue number or URL. When there is no argument, use the spec issue made earlier in this conversation. When there is none, ask the user for the number and end the turn. One slice is a valid plan.

## Steps

### 1. Read the spec

Read `${CLAUDE_PLUGIN_ROOT}/TRUST.md` first and follow it.

Use `gh api` REST calls only. Get `{owner}/{repo}` from the last two path parts of `git remote get-url origin`, without `.git`.

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/read-trusted-issue.sh" {owner}/{repo} {spec}` gives the labels, the body and each trusted `## Spec update` comment. The body is the current spec. Each comment says what changed and why.

When the script exits `1`, stop: a person with write access must open the spec. Tell the user to run `flow-state:to-spec`. Show each `SKIPPED COMMENT` line under the plan.

Done when you hold the spec body and it has the label `spec`. When the issue has no `spec` label, or no Implementation Decisions section, stop and tell the user to run `flow-state:to-spec` first.

### 2. Explore the codebase

Explore the code on `origin/<default branch>`, if you have not already. Get the default branch with `gh api repos/{owner}/{repo} --jq .default_branch`. Name slices in the vocabulary of the project's `GLOSSARY.md`. Respect the ADRs in `docs/adr/` for the area you change.

Look for a **prefactor**: a change that makes the feature easy to build. "Make the change easy, then make the easy change." A prefactor is its own slice, first in the order, with no behaviour change.

Done when every decision in the spec maps to the modules and files it changes.

### 3. Draft the slices

Make each slice vertical: data, logic, UI and tests together. Put plumbing that users never see into the first slice that calls it. Give each slice a shape from [slicing-rules.md](references/slicing-rules.md#slice-shapes). For a wide mechanical change, use expand–contract from the same file.

Done when every decision in the spec belongs to exactly one slice.

### 4. Run the shippable test

Check each slice against every line of [the shippable test](references/slicing-rules.md#the-shippable-test), in order. Then check the plan against the [size signals](references/slicing-rules.md#size-signals).

Done when every slice passes every line.

### 5. Get approval

Show the plan in chat as the table in [Plan format](#plan-format). Under it, add short notes on size and dependencies, and give the length of each dependency chain. For one slice, start with "Single slice, ships alone."

Ask the user:

- Is the size of the slices right, or are they too coarse or too fine?
- Is each dependency real: does each slice depend only on what truly gates it?
- Should any slices merge or split?

Then end the turn and wait. Only an explicit approval from the user counts. When the user asks for changes, apply them, show the plan again, and wait again.

Done when the user approves the plan.

### 6. Publish the slices

Follow [publish-slices.md](references/publish-slices.md): ensure the `slice` label, create one issue per slice, add each one to the spec as a sub-issue, set the "blocked by" dependencies, and post the slice list on the spec.

Done when every slice is a sub-issue of the spec, every dependency is set, and the comment is posted. Give the user the slice issue numbers in order, and offer `flow-state:implement-spec` as the next step.

## Plan format

One row per slice:

| # | Slice | User sees | Depends on | Proof | Rollback |
|---|---|---|---|---|---|
| 1 | What ships | Nothing / Flagged / Live | Earlier slices, other issues | The test that shows it works | Revert / Flag off |

Example, for spec #12 in `acme/web`:

| # | Slice | User sees | Depends on | Proof | Rollback |
|---|---|---|---|---|---|
| 1 | Status badges on product tiles | Live | Nothing | Each tile shows the badge for its status | Revert |
| 2 | "In stock" filter | Live | Slice 1 | The filter hides sold-out tiles | Revert |
| 3 | Sold-out badge | Live | Slice 2, and backend issue #9 | A sold-out tile shows the badge | Revert |

Each slice is vertical, useful alone, and about 150 to 260 lines. The first slice is a thin end-to-end tracer bullet. Each later slice adds to it.

Keep file paths and code snippets out of the plan and the slice issues: they go out of date fast. The exception is a prototype snippet that states a decision more exactly than prose can (state machine, reducer, schema, type shape). Inline it, cut to the part that holds the decision, and say that it came from a prototype.
