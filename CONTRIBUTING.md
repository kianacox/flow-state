# Contributing

## Open a pull request

- Make all changes through a pull request. The `main` branch is protected.
- Make sure the `validate` and `scripts` checks pass. You cannot merge until `validate` passes.
- Write the PR title as a [Conventional Commit](https://www.conventionalcommits.org/), for example `feat: add the release skill` or `fix: correct the slice order`.

## Bump the version

Users get an update only when the version changes. Bump `version` in `plugins/flow-state/.claude-plugin/plugin.json` in every PR that changes `plugins/`. The `validate` check fails if you do not.

Use [semantic versioning](https://semver.org/):

| Bump  | When                                                                 |
| ----- | -------------------------------------------------------------------- |
| Patch | You fix a bug or change wording.                                     |
| Minor | You add a skill or a new behaviour.                                  |
| Major | You change how users call a skill, or what a skill writes.           |

Set the version in `plugin.json` only. Do not add `version` to `.claude-plugin/marketplace.json`.

## Validate locally

Run this command before you push:

```sh
claude plugin validate . && claude plugin validate plugins/flow-state --profile directory --strict
```

The `--profile directory` option needs Claude Code 2.1.305 or later.

Then run each script test in `tests/`. They need `jq`:

```sh
bash tests/read-trusted-issue.test.sh
```
