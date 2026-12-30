# Guidance files

The guidance file is the always-loaded context for every agent in the repo. Every line costs on every turn. Keep it to **pointers**.

## Layout

- **New repo:** write the content to `AGENTS.md`. Write `CLAUDE.md` with one line: `@AGENTS.md`.
- **Existing repo:** keep the current layout. Edit the file that holds the content. When only `CLAUDE.md` exists, edit `CLAUDE.md`. Create `AGENTS.md` only when neither file exists.

## What goes in

Only what the agent cannot find by looking:

- **Commands**: the four checks, the install command and the hook activation, as the root command names. The scripts themselves stay in the manifest or task runner. Drop the activation when the install already runs it.
- **Docs**: one line per doc, with the condition to read it.
- **Never**: what agents must never do in this repo. Phrase each line with its positive target first.

What stays out: dependency lists, versions, config values, the directory tree, lint rules. The manifest, the configs and the file system hold them. A copy goes stale.

## `AGENTS.md` template

Fill it from the interview. Remove a line that does not apply.

```markdown
# Agent guide

## Commands

Run every command from the repo root.

- Install: `<install command>`, then `<hook activation command>`
- Format: `<format command>`
- Check before you push: `<format-check> && <lint> && <typecheck> && <test>`

The git hooks run the same checks. CI runs them again on every PR.

## Docs

- Read `docs/CODING_STANDARDS.md` before you write or review code.
- Read `GLOSSARY.md` for the domain terms, when it exists.
- Read `docs/adr/` before you change a decision it records, when it exists.

## Never

- Commit through the git hooks. Never pass `--no-verify`.
- Write Conventional Commit messages. Allowed types: <types from interview topic 5>.
- Change dependencies only with the package manager, so the lockfile stays in step.
- <repo-specific line from interview topic 8>
```

## `docs/CODING_STANDARDS.md` template

Judgement calls only: the rules a reviewer applies and no tool can check. `flow-state:code-review` reads this file for its Standards axis and skips what tooling enforces. A rule that a linter, formatter or type checker can enforce goes into that tool's config instead.

```markdown
# Coding standards

These are the judgement calls. The formatter, linter and type checker enforce the mechanical rules; their configs are the source of truth for those.

## Naming

- <from interview topic 7, for example: name a function for what it returns, not how it works>

## Errors

- <for example: return a typed result for expected failures; throw only for programmer errors>

## Module boundaries

- <for example: a feature folder exports through its index file only>

## Comments

- <for example: names, types and small functions carry the meaning. Write a comment only for a why the code cannot express>
```

Keep each rule to one line, with an example when the rule is not obvious.

## Move judgement calls out

On the existing path, read the guidance file line by line. A line is a **judgement call** when it tells a reviewer how to write code and no tool checks it (for example, "prefer small pure functions"). Move each judgement call into `docs/CODING_STANDARDS.md`, under the matching heading of the template below. In the guidance file, keep one pointer: `Read docs/CODING_STANDARDS.md before you write or review code.` A line that a tool could enforce goes into that tool's config, not into either file. Commit the move on its own: `docs: move coding standards out of <guidance file>`.

## Legacy `CONTEXT.md`

On the existing path, when `CONTEXT.md` exists and `GLOSSARY.md` does not, rename it: `git mv CONTEXT.md GLOSSARY.md`. Do the same for `CONTEXT-MAP.md` → `GLOSSARY-MAP.md`. Update every reference to the old names (`git grep -n CONTEXT`).
