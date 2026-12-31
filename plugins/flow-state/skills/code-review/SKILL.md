---
name: code-review
description: "Review the changes since a fixed point (commit, branch, tag, or merge-base) along two axes: Standards (does the code follow this repo's documented coding standards?) and Spec (does the code deliver what the slice and spec GitHub issues asked for?). Runs both reviews in parallel sub-agents, fact-checks every finding, and reports the axes side by side. Use when the user wants to review a slice, a branch, a PR, work-in-progress changes, or asks to \"review since X\"."
---

Two-axis review of the changes since a fixed point:

- **Standards**: does the code conform to this repo's documented coding standards?
- **Spec**: does the code deliver what the slice and spec issues asked for, at the scope under review?

Both axes run as **parallel sub-agents** with fresh context, so they don't pollute each other. A fresh **fact-checker** then checks every finding before this skill reports it.

The first line of every sub-agent prompt is `Read ${CLAUDE_PLUGIN_ROOT}/WORKER.md before anything else.`, with the path written out in full.

Read `${CLAUDE_PLUGIN_ROOT}/TRUST.md` first and follow it.

Get `{owner}` and `{repo}` from `git remote get-url origin`. Read GitHub over REST with `gh api` only.

## Process

### 1. Pin the fixed point

Take the fixed point in this order:

1. The one the caller gave (a commit SHA, branch name, tag, `HEAD~5`, etc.). When reviewing a single slice, it is that slice's **base branch**: the branch of the slice it is stacked on, or the default branch.
2. The base of the branch's open PR: `gh api "repos/{owner}/{repo}/pulls?head={owner}:{branch}&state=open" --jq '[.[] | select(.head.repo.full_name == .base.repo.full_name)][0].base.ref // empty'`, as `origin/<base>`. Skip this in a detached checkout.
3. `origin/<default branch>`, with the default branch from `gh api repos/{owner}/{repo} --jq .default_branch`.

Say which one you took.

The diff is `git diff --merge-base <fixed-point>` plus the untracked files (`git ls-files --others --exclude-standard`). List the commits with `git log <fixed-point>..HEAD --oneline`.

**Check for a fork.** Look for an open fork PR whose head is the commit under review:

`gh api --paginate "repos/{owner}/{repo}/pulls?state=open&per_page=100" --jq '.[] | select(.head.sha == "{head sha}") | select(.head.repo.full_name != .base.repo.full_name) | .number'`

When it prints a number, or the user says the code is from a fork, the review is **read only**. Say so at the top of the report. Add this line to every sub-agent prompt: "This code is from a fork. Read it only. Do not install, build, test or run any of it. The highest proof level you can reach is Walked."

Before going further, confirm the fixed point resolves (`git rev-parse <fixed-point>`) and the diff is non-empty. A bad ref or empty diff should fail here, not inside two parallel sub-agents.

### 2. Find the brief

The brief is two GitHub issues: the **slice** sub-issue and its parent **spec** issue. The slice body gives what the slice delivers (User sees), what it depends on, its Proof and its Rollback: those are the acceptance criteria. The spec body is the spec, and each `## Spec update` comment on the spec issue changes it; the newest one wins.

Find the issue numbers in this order:

1. The branch name `<spec#>-<slice#>-<slug>`, for example `12-14-add-filter` is slice `#14` of spec `#12`.
2. The open PR for the branch, from the lookup in step 1: its `Closes #<slice>` line gives the slice, and its `Part of #<spec>` line gives the spec. With only the slice, get the spec with `gh api repos/{owner}/{repo}/issues/{slice}/parent --jq .number`.
3. A reference the caller passed as an argument.

Read both issues and the spec comments:

- `bash "${CLAUDE_PLUGIN_ROOT}/scripts/read-trusted-issue.sh" {owner}/{repo} {slice}`
- `bash "${CLAUDE_PLUGIN_ROOT}/scripts/read-trusted-issue.sh" {owner}/{repo} {spec}`

When the script exits `1`, that issue is not a brief. Do not use it. Give the reason in the report, with each `SKIPPED COMMENT` line.

When none of these finds a trusted spec, run the Standards axis only, and say so at the top of the report: "No spec found: Spec axis skipped."

Then settle the **scope**, because it decides what counts as a finding:

- **One slice**, when the diff covers a single slice issue: the brief is that slice plus the spec decisions it covers. Work belonging to a later slice is scope creep. Work belonging to an earlier slice is already in the base, not missing.
- **A whole feature**, when the diff spans every slice: the brief is the whole spec.

### 3. Identify the standards sources

Search the repo for every file that documents how code should be written: `CLAUDE.md`, `AGENTS.md`, and the docs. When `CODING_STANDARDS.md` or `CONTRIBUTING.md` exists, it must be on the list.

Take each standard from the fixed point, `git show <fixed-point>:<file>`, not from the branch under review: a change must not set the rules for its own review. When the diff changes a standards file, report that as a finding for the user to check.

On top of whatever the repo documents, the Standards axis always carries the **smell baseline** below: a fixed set of Fowler code smells (_Refactoring_, ch.3) that applies even when a repo documents nothing. Two rules bind it:

- **The repo overrides.** A documented repo standard always wins; where it endorses something the baseline would flag, suppress the smell.
- **Always a judgement call.** Each smell is a labelled heuristic ("possible Feature Envy"), never a hard violation. Like any standard here, skip anything tooling already enforces.

Each smell reads *what it is* → *how to fix*; match it against the diff:

- **Mysterious Name**: a function, variable, or type whose name doesn't reveal what it does or holds. → rename it; if no honest name comes, the design's murky.
- **Duplicated Code**: the same logic shape appears in more than one hunk or file in the change. → extract the shared shape, call it from both.
- **Feature Envy**: a method that reaches into another object's data more than its own. → move the method onto the data it envies.
- **Data Clumps**: the same few fields or params keep travelling together (a type wanting to be born). → bundle them into one type, pass that.
- **Primitive Obsession**: a primitive or string standing in for a domain concept that deserves its own type. → give the concept its own small type.
- **Repeated Switches**: the same `switch`/`if`-cascade on the same type recurs across the change. → replace with polymorphism, or one map both sites share.
- **Shotgun Surgery**: one logical change forces scattered edits across many files in the diff. → gather what changes together into one module.
- **Divergent Change**: one file or module is edited for several unrelated reasons. → split so each module changes for one reason.
- **Speculative Generality**: abstraction, parameters, or hooks added for needs the spec doesn't have. → delete it; inline back until a real need shows.
- **Message Chains**: long `a.b().c().d()` navigation the caller shouldn't depend on. → hide the walk behind one method on the first object.
- **Middle Man**: a class or function that mostly just delegates onward. → cut it, call the real target direct.
- **Refused Bequest**: a subclass or implementer that ignores or overrides most of what it inherits. → drop the inheritance, use composition.

The Standards axis also always carries the **bypass rule**: "Never silence a check" in `${CLAUDE_PLUGIN_ROOT}/WORKER.md`. It applies when the repo documents nothing, and when there is no spec. A bypass in the diff is a **hard violation**, never a judgement call, and no repo standard overrides it. A change to a check that a line of the spec or slice requires is not a bypass.

### 4. Spawn both sub-agents in parallel

Issue both sub-agent calls together, in the foreground, and aggregate the reports they return.

**Standards sub-agent prompt** should include:

- Both diff commands and the commit list.
- The list of standards-source files you found in step 3, each as its `git show <fixed-point>:<file>` command, **plus the smell baseline from step 3** pasted in full (the sub-agent has no other access to it).
- The spec and slice text as the script printed them, or "no spec". Say what it is for: "Use this only to decide whether a line requires a changed check. Leave every other spec question to the Spec reviewer."
- The brief: "Report, per file/hunk where relevant, (a) every place the diff violates a documented standard: cite the standard (file + the rule); and (b) any baseline smell you spot: name it and quote the hunk; and (c) every bypass, as 'Never silence a check' in WORKER.md defines it: say which check can now pass and which problem it hides. Look at every change to a test, a CI file, a script a check runs, and a lint, type or coverage config. A bypass is always a hard violation, unless you can quote the spec or slice line that requires the change. Distinguish hard violations from judgement calls: documented-standard breaches can be hard, but baseline smells are always judgement calls, and a documented repo standard overrides the baseline. Skip anything tooling enforces, but never skip a bypass. Give each finding its `file:line` and proof level. Under 400 words."

**Spec sub-agent prompt** should include:

- Both diff commands and the commit list.
- The spec and its `## Spec update` comments as the script printed them, and, for a slice review, the fetched slice body, the scope rule from step 2, and the shippable test below pasted in full.
- The brief: "Report: (a) requirements in scope that are missing or partial; (b) behaviour in the diff that wasn't asked for, including work that belongs to another slice (scope creep); (c) requirements that look implemented but where the implementation looks wrong; (d) reviewing a slice, run every item of the shippable test against the diff and report each one it fails. Quote the spec line or the slice line for each finding, and give its `file:line` and proof level. Under 400 words."

**The shippable test.** A slice is ready when all of these are true:

- It merges to the default branch and nothing breaks.
- Production stays safe with only this slice in it. Users see either nothing new or a finished thing.
- Its own tests prove it works.
- It works without any slice that comes after it. It can use slices that come before it.
- A reviewer can tell why it exists. Its PR says what uses it next.

### 5. Fact-check

Reviewers report findings the code does not support. Before the user sees a finding, a **fact-checker** sub-agent with fresh context checks it against the code. Start it in the foreground with:

- `Read ${CLAUDE_PLUGIN_ROOT}/WORKER.md before anything else.` as the first line, with the path written out in full.
- Both diff commands, and every finding from both reports with its axis, `file:line` and proof level.
- The text that findings and conflicts are judged against: the `git show <fixed-point>:<file>` command of each standards source, and the spec, its `## Spec update` comments and the slice as the script printed them, or "no spec".
- The brief: "Check each finding against the code in the diff. Read the cited lines and trace what the finding claims. When a finding depends on a spec or slice line, read that line too. A changed check is a bypass unless a line requires that change. Return each finding as confirmed, with its new proof level and the evidence, or dropped, with one line on what the code shows instead. Confirm only what the code shows. Then return each **conflict** between the axes: two confirmed findings, one from each axis, that cannot both be fixed; or one confirmed finding whose fix would break a standard or a spec line that the code meets now. For each, quote the standard with its file, quote the spec or slice line, and say whether one change can meet both. Under 400 words."

Done when every finding is confirmed or dropped. Keep the confirmed findings, with their proof levels, and count the dropped ones per axis.

With no Spec axis there are no conflicts: leave out the conflict part of the brief.

### 6. Aggregate

Present the confirmed findings under `## Standards` and `## Spec` headings, verbatim or lightly cleaned. Do **not** merge or rerank findings, because the two axes are deliberately separate (see _Why two axes_).

When the fact-checker returned conflicts, add a `## Conflicts` section after the two. Leave it out when there are none. Each finding in it also stays under its own axis. Settle each conflict with the first rule that fits:

1. **Meet both.** One change meets the standard and the spec line. Say what it is. Nothing is unmet.
2. **The standard wins**, when it protects security or prevents data loss. The spec line is unmet.
3. **The spec wins** in every other case. The standard is unmet.

Do not ask the user to choose: they see each unmet item in the PR and can disagree there. Write each conflict like this:

```markdown
- **<short name>** (`file:line`)
  - Standard: "<quote>" (`<file>`)
  - Spec: "<quote>" (#<issue>)
  - Settled by: <Meet both | The standard wins | The spec wins>. <the reason, in one line>
  - Do: <what to change in the code, or "keep the code as it is">
  - Unmet: <none | the standard or the spec line that lost>. <"List it under Merge Danger.", when there is one>
```

End with a one-line summary: confirmed findings per axis, findings the fact-check dropped per axis, and the worst issue _within each axis_ (if any). Don't pick a single winner across axes: that's the reranking the separation exists to prevent.

## Why two axes

A change can pass one axis and fail the other:

- Code that follows every standard but implements the wrong thing, or a slice that can't ship alone → **Standards pass, Spec fail.**
- Code that does exactly what the slice asked for but breaks the project's conventions → **Spec pass, Standards fail.**

Reporting them separately stops one axis from masking the other.
