# Security policy

## Report a vulnerability

Report it privately through GitHub:

1. Open the [Security tab](https://github.com/kianacox/flow-state/security) of this repo.
2. Select **Report a vulnerability**.
3. Describe the problem, the affected skill or script, and the steps to reproduce it.

Do not open a public issue for a vulnerability.

## What to expect

- You get a reply on the report.
- A confirmed problem gets a fix on `main` and a new plugin `version`.
- The fix is credited to you in the advisory, if you want.

## Scope

flow-state is a set of Claude Code skills and small bash scripts. In scope:

- a skill that makes Claude run an unsafe command or leak data;
- prompt injection: text from a person without write access that changes what a skill does;
- a script in `plugins/flow-state/scripts/` or `plugins/flow-state/skills/*/scripts/` that can be abused;
- a hook or setting that `setting-up-repo` writes into a target repo and that weakens its safety.

Out of scope: bugs in Claude Code, GitHub or the `gh` CLI. Report those to their owners.
