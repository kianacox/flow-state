---
name: pr
description: Write a PR body, or push a branch and open or update its PR. Use before every PR is created, whenever you write or change a PR body, or when the user asks to open a PR for a branch.
argument-hint: "[slice issue number]"
metadata:
  credits:
    skill: show-me
    author: Dex Horthy
    organisation: HumanLayer
    url: "https://github.com/humanlayer/skills/blob/main/plugins/show-me/skills/show-me/SKILL.md"
---

Read `${CLAUDE_PLUGIN_ROOT}/TRUST.md` first and follow it. Read each issue with its trust script.

Pick the path first:

- **Body only**: a caller opens the PR itself (`flow-state:implement-spec` does). The caller gives the slice issue, the spec issue, the base branch, the PR it is stacked on when there is one, the test results, and each unmet item and spec gap. Read the slice issue for its **User sees**, **Depends on** and **Rollback** sections. Write the body to a file in your scratchpad. Give back its path and a PR title: a conventional commit drawn from the commits and the slice title. Leave the push and the PR to the caller.
- **Open it**: anyone else, for example `/flow-state:pr 14` on a branch. Follow [`references/open-pr.md`](references/open-pr.md). It pushes the branch, writes the body with this file, and creates or updates the PR over the REST API.

Use this template for the PR body:

```markdown
Closes #14
Part of #12

> Stacked on #41 (`12-13-add-list`). Merge #41 first; the diff shows only this slice.

## Summary

<diagram, diff-sketch, or tree>

## Evidence

**Local tests:** ran `<command>`: <result>; not run `<command>`: <reason>; … (or: not run: <reason>)

- **Before:** <output/failing test run>
  **After:** <output/passing test run>

## Merge Danger

**Door:** <one-way or two-way>

<optional: description>

**Blast Radius:** <one-word description>

<optional: potential ramifications of merge>

<optional: one line for each unmet item and spec gap>

## QA plan

<from flow-state:qa-plan>
```

## Sections

Skip all preambles and keep prose brief. Use the user's domain language from the project's `GLOSSARY.md`, when it has one.

### Issue lines

Two lines at the top:

- `Closes #<slice>`: the slice sub-issue this PR delivers. Use `Closes` so merging closes the issue.
- `Part of #<spec>`: the parent spec issue. It does not close the spec.

With no slice issue (a fix or chore outside a spec), write one line, `Closes #<issue>`, or leave both lines out when there is no issue.

### Base line

One quoted line under the issue lines. It names what this PR is stacked on, so a reviewer knows why the diff is small and what to merge first:

- **Stacked**: the base is another slice's branch. ``> Stacked on #41 (`12-13-add-list`). Merge #41 first; the diff shows only this slice.``
- **Not stacked**: the base is the default branch. ``> Based on `<default branch>`. Ships on its own.``

### Summary

Pick the smallest view that makes the key point clear.

- Show logic or an algorithm as pseudocode:

```text
on(save)
  if content is unchanged
    return cached result
  write new content
  return fresh result
```

- Show runtime control flow as a call tree:

```text
submitForm
  createSession
    persistPrompt
    launchAgent
  navigateToSession
```

- Show UI structure as a component tree, including state and module boundaries that matter:

```text
<SessionPage> (apps/example/src/routes/session.tsx)
  useSessionEvents()
  <SessionToolbar>
    <RunSkillButton> (packages/ui)
```

- Show file responsibility or a broad refactor as a shallow file tree:

```text
src/
├── commands/       # parses user actions
├── sessions/       # owns session state
└── transport/      # sends API requests
```

- Show component interaction, control flow, or data flow with Mermaid:

```mermaid
sequenceDiagram
    participant User
    participant UI
    participant Daemon
    User->>UI: choose command
    UI->>Daemon: send expanded prompt
    Daemon-->>UI: stream result
```

- Use `diff` when the point is what changes and the surrounding shape already exists. Match the diff shape to the topic.

For a component change:

```diff
 <SessionPage>
   useSessionEvents()
   <SessionToolbar>
+    <RunSkillButton />
   <SessionTimeline>
+    <SkillResultCard />
```

For a file-layout change:

```diff
 src/
 ├── commands/
+│   └── show-me.ts       # expands the slash command
 ├── sessions/
-└── transport.ts
+└── transport/
+    ├── client.ts
+    └── stream.ts
```

For a call-tree or call-stack change:

```diff
 submitForm
   createSession
     persistPrompt
+    expandSkillMention
     launchAgent
-  navigateToSession
+  navigateToSession
+    subscribeToEvents
```

For a state or control-flow change:

```diff
 on(save)
-  write content
+  if content is unchanged
+    return cached result
+  write new content
+  invalidate cache
```

- Show the whole block when most of it is new, when omitted context would hide ownership or order, or when the user needs a copyable target shape:

```ts
function expandSkill(command: string): string {
  const skillName = command.slice(1);
  return `use the ${skillName} skill`;
}
```

#### Guidance

Place each visual next to the short text it supports. Keep only the calls, files, props, states, and boundaries needed to answer the user's current question or the options to resolve the current discussion point.

You may use one of these, you may use several, it is unlikely you will use all of them. Use your judgement and don't overwhelm the user.

### Evidence

Open the section with the **local-tests line**, in every PR. Reviewers and the automated review read this one line to see which tests ran on this branch before the PR.

Take the results from the evidence you hold: your own runs, a subagent's report (`flow-state:implement-spec` runs `flow-state:tdd` in a subagent), or a CI-equivalent run on this branch. Write each command in backticks, with one result per command:

- Each check ran: `` **Local tests:** ran `make test`: 42 passed; ran `make lint`: passed. ``
- The checks ran, but no test file matched the change: `` **Local tests:** ran `make lint`: passed; ran `make typecheck`: passed; ran `make test`: no matching tests. ``
- Some checks ran, one did not: `` **Local tests:** ran `make test`: 42 passed; not run `make e2e`: no browser installed. ``
- No check ran: the reason. `` **Local tests:** not run: no Docker. ``
- A cloud agent with no app environment: `` **Local tests:** not run: no environment. ``

When you change the body of an open PR, keep its local-tests line unless you hold newer test evidence for this branch.

Then give concrete evidence that the change works. Show a before and after.

Use execution-based evidence: test results and console output. Show the exact test that now fails and passes, using pseudocode.

### Merge Danger

Describe whether it's a one-way or two-way door. You can walk back through two-way doors, but not one-way doors. A PR that is cheap to roll back is lower risk. Changes that involve destructive actions or hard-to-reverse decisions are one-way doors. The slice issue's **Rollback** section is a good start.

The blast radius is the potential impact or scope of the changes introduced by this PR. Consider all possibilities. Examples are layout shift, breakages for consumers, mobile responsiveness, etc.

List each check that this PR changes, loosens or removes: a test, a CI job, a lint or type rule, a threshold. Compare the diff with the spec and slice, and quote the line that requires the change. A new or stricter check needs no line.

```markdown
**Changed check:** `<file>`: <what changed>. Required by #<issue>: "<quoted line>"
```

When no line requires it, write `No spec line requires this.` in place of the quote, and tell the caller or the user: it can be a bypass, as `${CLAUDE_PLUGIN_ROOT}/WORKER.md` defines it.

`flow-state:fixing-ci` adds a `**Base CI fix:**` line here when it fixes a failure from the base in this PR, and a `**Changed check:**` line when its fix changes a check. When you change the body of an open PR, keep every such line.

List each **unmet item** and each **spec gap**. The section "When the standards, the spec and the code disagree" in `${CLAUDE_PLUGIN_ROOT}/WORKER.md` defines both. Read only that section. Take them from the caller, or from the review and build reports you hold. Leave the lines out when there are none:

- `**Unmet standard:** "<quote>" (<file>). <The rule that settled it, and what the code does instead>.`
- `**Unmet spec line:** "<quote>" (#<issue>). <The rule that settled it, and what the code does instead>.`
- `**Spec gap:** "<quote>" (#<issue>). <What was built instead, and why>.`

When you change the body of an open PR, keep every such line that is still true of the diff.

### QA plan

Write this section with the Skill tool and `flow-state:qa-plan`. Give it the diff, the slice issue's **User sees** section, and the Blast Radius items. It gives back the whole section, `## QA plan` heading included. Put it in the body as it is, in place of the template's `## QA plan` section.
