---
name: qa-plan
description: Write the QA plan section of a PR body. Use when `flow-state:pr` needs its QA plan, or when the user asks for a QA plan or manual test cases for a change.
---

Write the text of the `## QA plan` section of a PR body, and give it back to the caller. Write nothing else: no PR comments, no scripts, no changes to the PR.

A person reads only this section, then tests the change by hand in the running app. Keep the plan **lean**: the fewest cases that cover the change, each one runnable with no help from a developer. Use the user's words and screens, from the project's `GLOSSARY.md` when it has one. Name no files, functions or components, and give no shell commands.

Input: the diff, and the slice issue's **User sees** section when there is one. The caller can also give the **Blast Radius** items from the PR body.

## 1. Decide if QA is needed

Read the diff and **User sees**. When a user can see no change (a refactor, tests, tooling, a flag that stays off, an API no screen uses yet), write the section as one line and stop:

```markdown
## QA plan

No QA needed: <reason>.
```

**Done when:** you wrote the one line, or you know what a user sees change.

## 2. Write the cases

```markdown
## QA plan

| # | Case | Steps | Expect |
|---|---|---|---|
| 1 | <what this case proves> | <where to go, what to click and type> | <what the tester sees> |
```

Write **at most 5 cases**. Pick the main use of each new behaviour first, then the riskiest Blast Radius item. Merge cases that one set of steps proves together: each row tests something no other row tests.

- **Steps:** start from a screen the tester can reach. Name each control by the label the app renders, with the menu or row it sits in (`⋮ "More actions" → Edit`). Read the component that renders each screen to get the labels; the diff alone does not show them.
- **Test values:** each value passes the field's validation (the form schema and the server rule). Read the rule before you pick the value. The one exception is a case that tests invalid input on purpose.
- **Expect:** a result the tester can see: text, a state or a count on the screen. It is **discriminating**: it differs with the change and without it. State the without-change result to yourself. When it matches Expect, rewrite the case or drop it. A case that proves an existing feature still works is the exception; write "still works" in its Case cell.

**Done when:** the table has 1 to 5 rows, every Expect is discriminating or marked "still works", every label was read in the component that renders it, and every test value passes its validation rule.
