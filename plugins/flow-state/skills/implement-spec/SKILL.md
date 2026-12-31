---
name: implement-spec
description: "Implement a spec issue and its slice sub-issues in code, one PR per slice, with the PRs stacked by base branch along the slice dependencies. Use when the user wants to build, implement or ship a spec after /flow-state:to-slices, or passes a spec issue number to implement."
---

The argument is a **spec issue** number or URL: a GitHub issue with label `spec` whose body is the spec. Its **slices** are its sub-issues, label `slice`. Each slice body holds User sees, Depends on, Proof and Rollback. Implement every slice, **one PR per slice**, and stack the PRs by base branch.

The slices' GitHub "blocked by" dependencies make them a **task graph**, not a list of steps. So there is always a **frontier**: the slices whose dependencies are already built and which can therefore be grabbed.

A **stack** is a chain of PRs where each PR's base is the branch of the PR below it. The bottom PR's base is the default branch. The **layout** maps the task graph onto bases: each slice's **base** is the branch directly below it. Each slice gets its own branch, its own review and its own PR, and its diff shows only its own work.

A **GitHub stack** is GitHub's own link between the PRs of a stack. It must be one straight chain of at least two PRs. When its bottom PR merges, GitHub rebases the rest and points the next PR at the default branch.

Run to the end with no stops. The user approved the slices in `flow-state:to-slices`; that was the only human stop. When something fails, start the skill that fixes it. Never merge.

Communication to and from subagents should be sparse. Communicate primarily through **context pointers**: the spec issue, the slice issue, research notes, and previous commits. Don't duplicate information already available via pointers. The first line of every subagent brief is `Read ${CLAUDE_PLUGIN_ROOT}/WORKER.md before anything else.`, with the path written out in full.

Run **implementer subagents** in the background where possible for maximum concurrency.

Read `${CLAUDE_PLUGIN_ROOT}/TRUST.md` first and follow it.

Use `gh api` REST only. Get `{owner}` and `{repo}` from `git remote get-url origin`, and the default branch from `gh api repos/{owner}/{repo} --jq .default_branch`.

## Steps

### 1. Read the plan

Read the spec and its slices from GitHub:

- Spec: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/read-trusted-issue.sh" {owner}/{repo} {spec}`. It must have the label `spec`. Each `## Spec update` it prints changes the spec; the newest one wins.
- Slices: `gh api repos/{owner}/{repo}/issues/{spec}/sub_issues --paginate --jq '.[] | [.number, .state, .repository_url, ([.labels[].name] | join(","))] | @tsv'`. Keep only the sub-issues of this repo with the label `slice`, and list the others in the hand-off. Read each open slice with the same script.
- Dependencies, for each slice: `gh api repos/{owner}/{repo}/issues/{slice}/dependencies/blocked_by --jq '.[] | {number, state}'`.

Sort each blocker:

- An open slice of this spec is a dependency in the task graph.
- A closed issue is already done. It drops out.
- An open issue outside this spec blocks the slice for this run. Leave that slice out, and list it in the hand-off with its blocker.

A closed slice is already built and merged. Leave it out; its dependents base on the default branch.

**Stop** when the script exits `1` for the spec or for an open slice. Tell the user which issue has an untrusted author, and that a person with write access must open it again.

Done when you hold every open slice with its dependencies, its Proof and its Rollback. If the spec has no slices, stop and tell the user to run `/flow-state:to-slices` first.

Name each slice's branch `<spec#>-<slice#>-<slug>`, with the slug from the slice title in lowercase kebab case, at most five words. For example `12-14-add-filter` for slice `#14` of spec `#12`.

### 2. Set the layout

Place each slice by its dependencies:

- **No dependencies**: its base is the default branch. It starts a new stack.
- **One dependency**: its base is that dependency's branch.
- **Fan-out**: two or more slices can share one dependency. Each has that dependency's branch as its base, so the stack branches there.
- **Join**: for a slice with two or more dependencies, put the chains of its dependencies one after the other. The bottom of each later chain takes the top of the chain before it as its base. The join slice goes on top. This is the only place the layout adds a dependency the plan does not have. Report each one in the hand-off.

Done when every slice has a base.

### 3. Explore (optional)

If the slices need exploration (codebase files, external documentation), use an **exploration subagent**. It must save its markdown notes to a temp directory outside the repo, reachable by every later subagent, so **implementer subagents** can focus on implementation. The notes live for this run only.

Done when each implementer has notes to point at instead of legwork to repeat.

### 4. Work the frontier

Run `git fetch origin`. Leave the main checkout alone: every slice works in its own worktree.

A slice joins the frontier when every dependency has passed **Fix the review**. Take every slice on the frontier at once. The frontier follows the task graph, not the layout, so slices that branch off the same parent build in parallel.

Each slice gets one **slice worktree** at `<repo>/../<repo name>-<slice branch>`. Create it yourself when the slice reaches the frontier: `git worktree add -b <slice branch> <slice worktree> <start point>`. The start point is the dependency's branch, or `origin/<default branch>` with no dependency; for a join slice it is its base. Then install the dependencies with the repo's locked install command (find it in CI, the manifest scripts or `AGENTS.md`): a new worktree has none of the repo's installed dependencies, so the pre-commit hooks can skip without an error. Give each subagent for the slice the path of its slice worktree, and spawn it without worktree isolation, because isolation always branches from the default branch.

**The repo's own commands come first.** For **Build it**, **Review it**, a bug fix and the PR body, use the repo's own skill or command when it can do the whole step and give back what the next step needs: a commit, the findings, or a body file and a title. Otherwise use the flow-state skill named in the step. Always use the flow-state skill for **Rebase it onto its base**, **Fix its CI** and **Cascade changes**: they need modes that a repo command does not have. Say which command to use in each subagent's brief. For those three steps, write "Always use `flow-state:<skill>`" in the brief.

Run this pipeline for each slice:

**Build it.** An **implementer subagent** calls the Skill tool with `flow-state:tdd` to build the slice in its slice worktree. Its brief names the slice issue and the spec issue. It commits to the slice branch, and it neither pushes nor opens a PR. It reports each spec gap, as `WORKER.md` says. A spec gap does not stop the run.

**Sweep its comments.** Once the implementer reports done, a **comment sweep subagent** deletes the slice's code comments with the brief in [references/comment-sweep.md](references/comment-sweep.md).

**Review it.** Once the comment sweep reports done, a **new** review subagent calls the Skill tool with `flow-state:code-review` in the slice worktree, with the slice's base as the fixed point: the dependency's branch, or `origin/<default branch>`.

**Fix the review.** A single **implementer subagent** in the slice worktree fixes everything the review raised and every symbol the comment sweep flagged, and commits. It settles clashing findings as "When the standards, the spec and the code disagree" in `WORKER.md` says, also when the review has no `## Conflicts` section. It reports each unmet item and each spec gap.

**Review a changed slice again.** Before you open each PR, read the spec again with the script. When a new `## Spec update` changes a slice that is already built, do **Review it** and **Fix the review** again for that slice. Do it before **Open its PR**, or before the next push, if its PR is open.

**Rebase it onto its base.** Wait until the slice's base has an open PR, unless the base is the default branch. Separate stacks never wait for each other. Then an **implementer subagent** in the slice worktree rebases the slice branch onto the current tip of its base (`origin/<default branch>` after a fresh `git fetch`, or the base branch). It calls the Skill tool with `flow-state:fixing-merge-conflicts` in its **No PR yet** mode, which resolves the conflicts and verifies but pushes nothing.

**Open its PR.** Call the Skill tool with `flow-state:pr` on its **Body only** path. Give it the slice issue, the spec issue, the base branch, for a stacked slice the PR it is stacked on, the test results from the implementer reports, and every unmet item and spec gap from them. It gives back a body file path and a PR title. Write the title to a file too.

When it reports a changed check that no spec line requires, do not push. An **implementer subagent** in the slice worktree undoes that change, fixes the cause or leaves the check red, and commits. Then write the body again, until it reports none.

Then, in the slice worktree:

1. `git push -u origin <slice branch>`
2. `gh api repos/{owner}/{repo}/pulls -F title=@<title file> -f head=<slice branch> -f base=<base> -F body=@<body file> --jq .number`

**Fix its CI.** Once the PR is open, a **background** implementer subagent calls the Skill tool with `flow-state:fixing-ci` on the PR, in the slice worktree. `fixing-ci` waits for CI to finish and fixes the checks that fail. It fixes failures caused by the base too, in the lowest open PR of the stack. It runs until the checks are green, or until only failures it cannot fix are left. The subagent skips the offer to apply the prevention recommendations and returns them to you, with every failure left and its type, the skipped checks, the existing bypasses it found, and each spec gap and unmet item its fixes made. When its report has a **Pending** fix, it could not start a checker. Do the caller's part of `${CLAUDE_PLUGIN_ROOT}/skills/fixing-ci/references/check-the-fix.md`, section 3: start the checker, then an implementer subagent that resumes. Repeat until no fix is pending; only then has **Fix its CI** finished. CI never blocks the frontier: slices that depend on this one start without waiting.

**Cascade changes.** When a branch that already has an open PR changes, every branch stacked above it must move onto its new tip. This includes a push from **Fix its CI**. A base fix needs no cascade from you: `fixing-ci` cascades it itself.

1. Find the branches above it: every PR of this repo (not of a fork) whose base is the changed branch, and every PR above those. Wait until any **Fix its CI** running in their slice worktrees finishes.
2. Start an **implementer subagent** that calls the Skill tool with `flow-state:fixing-merge-conflicts` with `<PR of the changed branch> update`, and the path of the slice worktree of each PR above. In `update` mode it skips a PR that is up to date, so it starts the cascade at the changed branch and reaches every fan-out above it. It rebases each branch, resolves semantic conflicts by the spec's intent, verifies, pushes, and cascades up the stack. It reports each spec gap and unmet item that its changes made, with the PR.
3. Start **Fix its CI** again for each PR it pushed, because the push starts CI again.

Then re-check the frontier: a completed slice usually unblocks others. Start them immediately.

**Link the stacks.** Do this once, after every slice from step 1 has an open PR on its base, every **Fix its CI** has finished and no cascade is left to run. Give the script the PR numbers of all those slices together, in any order:

```sh
bash "${CLAUDE_PLUGIN_ROOT}/scripts/link-prs-as-stack.sh" {owner}/{repo} <pr number> <pr number> ...
```

It links the longest chain of each stack, from the bottom. On a repeated run it keeps a GitHub stack that is there, and adds the PRs that now follow its top PR. It prints one line for each result:

- `STACK 12: #7 #8 #9`: these PRs are in GitHub stack 12, bottom to top.
- `OUTSIDE #10: base <branch>`: the stack branches here, and this PR is not on the linked chain. Its base stays as it is.
- `SINGLE #11: base <branch>`: this PR has no stack, so there is nothing to link.
- `FAILED #7 #8: <reason>`: these PRs are not linked.
- `UNKNOWN #7 (stack 12) #8: <reason>`: nobody knows if these PRs are linked. Never treat them as not linked.
- `SKIPPED #6: <reason>`: this PR is merged, closed or from a fork.

`(stack 12)` after a PR means that GitHub said the PR is in that GitHub stack. An `OUTSIDE` PR can be in a GitHub stack of its own.

When a line says `FAILED` or `UNKNOWN`, run the script once more, and keep the output of the last run. A failure never stops the run: go to the hand-off.

Done when the script has run for the PRs of every slice from step 1.

### 5. Hand off

Check each PR's CI state fresh, then report to the user:

- **Stacks.** Each stack in order from the bottom, with each PR's number, its base branch and its CI state: green, or each failure left with its type from `fixing-ci`, what was tried and why it is stuck. Name each skipped check, for example "green, 2 skipped: docs, e2e". Show where a stack branches at a fan-out.
- **Left out.** Each slice blocked by an open issue outside this spec, with its blocker.
- **Spec gaps and unmet items.** For each PR, every one that a subagent reported, also after the PR opened. For each, give what "When the standards, the spec and the code disagree" in `${CLAUDE_PLUGIN_ROOT}/WORKER.md` says to report. The user decides whether to change the spec or the standard.
- **Repo commands.** Each of the repo's own commands you used in place of a flow-state skill.
- **Skipped text.** Each `SKIPPED COMMENT` line from the script, with its author and link.
- **Added dependencies.** Each dependency the join rule added.
- **Prevention.** The prevention recommendations from every **Fix its CI**, with duplicates merged and the run counts added, ranked by count. Ask whether to apply them.
- **Existing bypasses.** Each suspect that **Fix its CI** found in the checks, with duplicates merged. No agent changed them.
- **GitHub stacks.** From the output of **Link the stacks**: the PRs of each GitHub stack, bottom to top. Then each `OUTSIDE` PR with its base, and its own GitHub stack when the line shows one. For each `UNKNOWN` line, give the reason and any stack number, and tell the user to look for a stack on the page of each PR before a merge. For each `FAILED` line, give the reason. When the reason is that the base is not the default branch, tell the user to retarget that PR first. Then give the steps to link the PRs by hand:
  1. Open one of the PRs on GitHub. GitHub shows a banner on open PRs whose branches line up.
  2. Select the banner, and check the PRs in the preview. It lists them from top to bottom.
  3. Confirm.
- **How to merge.** Say which of these ways fits each stack, in this order. A `SINGLE` PR merges on its own.
  - **`OUTSIDE` PR with no stack number:** way 2, after the PR below it has merged.
  - **`OUTSIDE` PR with a stack number:** merge the PR below its GitHub stack first. Then check the base of the stack's bottom PR. When it is the default branch, way 1 fits. When it is not, GitHub refuses a retarget while the PR is linked. Take the stack apart with `gh api -X POST repos/{owner}/{repo}/stacks/{stack number}/unstack`, retarget the bottom PR, and link the PRs again with the banner.
  - **`UNKNOWN` PR:** give none of the ways. Tell the user to merge it only after the check on its page: way 2 or 3 on a linked PR can land the whole stack.

  The ways:
  1. **GitHub stack:** merge bottom-up, one PR at a time. Or merge the top PR to land the whole stack.
  2. **No GitHub stack, bottom-up:** merge the bottom PR. Before you merge the next one, make sure that its base is the default branch. If GitHub did not retarget it, do it yourself: `gh api -X PATCH repos/{owner}/{repo}/pulls/{number} -f base=<default branch>`. Without this, the PR shows as merged but its code never reaches the default branch.
  3. **No GitHub stack, top-down:** merge each PR into the one below it, and the bottom one into the default branch last. The `Closes` lines work only for a merge into the default branch, so close the other slice issues by hand.

  Always give this warning: merging the top PR lands the whole stack only when the PRs are in a GitHub stack. Without one, it merges into the branch below only.

  Separate stacks merge in any order. If a PR shows conflicts after a merge, run `/flow-state:fixing-merge-conflicts` on it.
- **After this run.** The built-in Auto-fix feature handles later CI events on these PRs when it is on. It needs the Claude GitHub App on the repo. Fix conflicts that appear after merges with `/flow-state:fixing-merge-conflicts`.
- Changing a lower PR ripples into every PR above it, so tell reviewers before doing it.

Then remove every slice worktree with `git worktree remove <slice worktree>`.

Merge nothing yourself, and leave the issues alone: each PR's `Closes #<slice>` line closes its slice.
