---
name: to-spec
description: Turn the current conversation into a spec and publish it as a GitHub issue labelled `spec`, with no interview. Use when the user wants a spec written after grilling, or wants to change an existing spec issue.
---

This skill turns the current conversation and your codebase knowledge into a spec. Do NOT interview the user; synthesize what you already know. The one check you make with the user is the test seams, and only when grilling did not agree them.

The spec is a GitHub issue with the label `spec`. The issue body is the spec.

## Process

### 1. Explore the repo

Explore the repo to learn the current state of the code, if you have not already. Use the vocabulary of the project's `GLOSSARY.md` throughout the spec. Respect the ADRs in `docs/adr/` for the area you change.

### 2. Settle the test seams

When `flow-state:grilling` ended with an agreed `## Test seams` section, use those seams as they are.

Otherwise, draft the seams by the rules in [Test seams](#test-seams). Show them to the user, end the turn, and wait. Done when the user agrees the seams.

### 3. Write the spec

Write the spec with the [spec template](#spec-template) into a temp file outside the repo.

### 4. Publish the issue

Read `${CLAUDE_PLUGIN_ROOT}/TRUST.md` first and follow it.

Use `gh api` REST calls only. Get `{owner}/{repo}` from the last two path parts of `git remote get-url origin`, without `.git`. This works for `https://`, `git@` and proxy remotes.

1. Ensure the label exists:
   `gh api repos/{owner}/{repo}/labels -f name=spec -f color=1d76db -f description="Feature spec"`
   A 422 `already_exists` error means the label is there. Go on.
2. Publish the spec:
   - When the conversation names an existing issue for this work, check its author with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/read-trusted-issue.sh" {owner}/{repo} {n}`. The author of an issue can always edit its body, so a spec must not live in a stranger's issue.
     - Exit `0`: put the spec in it, as below.
     - Exit `1`: create a new issue instead, and put `Based on #<n>` in Further Notes. Tell the user why.
   - To put the spec in an existing trusted issue:
     `gh api -X PATCH repos/{owner}/{repo}/issues/{n} -F body=@<file>`, then
     `gh api repos/{owner}/{repo}/issues/{n}/labels -f 'labels[]=spec'`.
   - Otherwise, create the issue. The title is the feature name in a few words:
     `gh api repos/{owner}/{repo}/issues -F title=@<title file> -F body=@<file> -f 'labels[]=spec' --jq '.number, .html_url'`

Done when GitHub returns the issue number. Give the user the issue URL, and offer `flow-state:to-slices` as the next step.

### 5. Change a published spec

The issue body is always the current spec. For each later change to the spec, first check the author as in step 4. On exit `1`, publish the changed spec as a new issue instead.

On exit `0`:

1. Edit the body: `gh api -X PATCH repos/{owner}/{repo}/issues/{n} -F body=@<file>`.
2. Add a comment that starts with `## Spec update` and says what changed and why:
   `gh api repos/{owner}/{repo}/issues/{n}/comments -F body=@<file>`.

When the spec already has slice sub-issues, list the slices the change affects in the comment.

## Test seams

A **test seam** is the place where tests drive the feature and observe its result.

- Prefer an existing seam to a new one.
- Use the highest seam that can observe the behaviour. When you need a new seam, put it as high as you can.
- Use as few seams across the codebase as possible. The ideal number is one.

**Test values.** A seam that drives a form uses values that pass the field's validation: both the form schema and the server rule. Read the rule in the code before you choose a value. To show special characters, pick ones the field accepts.

A behaviour that the validation blocks today cannot be tested or done through that form. This includes each error path that the spec shows to the user, for example a server rejection shown at a field. For each one, name one concrete input that passes the client validation and fails on the server. When a behaviour has no such input, do one of these:

- Make the validation change part of the spec.
- Put the behaviour in Out of Scope.
- Put the behaviour in a follow-up issue.

## Spec template

<spec-template>

## Problem Statement

The problem that the user is facing, from the user's perspective.

## Solution

The solution to the problem, from the user's perspective.

## User Stories

A LONG, numbered list of user stories. Each user story should be in the format of:

1. As an <actor>, I want a <feature>, so that <benefit>

<user-story-example>
1. As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending
</user-story-example>

This list of user stories should be extremely extensive and cover all aspects of the feature.

## Implementation Decisions

A list of implementation decisions that were made. This can include:

- The modules that will be built/modified
- The interfaces of those modules that will be modified
- Technical clarifications from the developer
- Architectural decisions
- Schema changes
- API contracts
- Specific interactions

Do NOT include specific file paths or code snippets. They may end up being outdated very quickly.

Exception: if a prototype produced a snippet that encodes a decision more precisely than prose can (state machine, reducer, schema, type shape), inline it within the relevant decision and note briefly that it came from a prototype. Trim to the decision-rich parts, not a working demo, just the important bits.

## Test seams

One entry per agreed seam:

- **<seam name>**: what it drives, what it observes, and the test values it uses (each passes validation).

## Testing Decisions

A list of testing decisions that were made. Include:

- A description of what makes a good test (only test external behavior, not implementation details)
- Which modules will be tested
- Prior art for the tests (i.e. similar types of tests in the codebase)

## Out of Scope

A description of the things that are out of scope for this spec.

## Further Notes

Any further notes about the feature.

</spec-template>
