# flow-state ready checklist

A repo is **flow-state ready** when every item below is `ok`. The new path builds every item. The existing path audits every item and fixes the gaps.

## Audit

Check each item with the probe in its row. Give each item one **state**:

- `ok`: present, and matches the rule.
- `missing`: not present.
- `differs`: present, but breaks the rule (for example, CI runs other commands than the hooks).
- `unknown`: the probe could not run (for example, no admin access for the ruleset). Say why in the fix column.

Show the result as one table, in checklist order:

```markdown
| # | Item | State | Proposed fix |
|---|---|---|---|
| 1 | Guidance file | differs | Move the copied script list out of `CLAUDE.md`; add a "Never" section |
| 7 | Git hooks | missing | Add lefthook with pre-commit, commit-msg and pre-push stages |
```

Write `ok` rows too, with `-` as the fix, so the user sees the full list.

## Items

| # | Item | Rule | Probe |
|---|---|---|---|
| 1 | Guidance file | New repos: content in `AGENTS.md`, and `CLAUDE.md` holds only `@AGENTS.md`. Existing repos keep their layout. It holds short pointers only: commands, where the docs are, what agents must never do. It copies no fact that a manifest or config holds. See [guidance.md](guidance.md) | Read `AGENTS.md`, `CLAUDE.md`, `.claude/CLAUDE.md`. Compare each fact with the manifest and configs |
| 2 | Coding standards | `docs/CODING_STANDARDS.md` holds judgement calls only, and the guidance file links to it. Mechanical rules live in the formatter, linter or hooks | Read the file. Mark each rule that a tool could enforce |
| 3 | Formatter | Configured, with a write command and a check command | Config file and scripts for the stack ([stacks.md](stacks.md)) |
| 4 | Linter | Configured, with a command | Same |
| 5 | Typecheck | A command, where the stack has a type checker | Same |
| 6 | Tests | A runner, a command, and at least one passing test | Run the test command |
| 7 | Git hooks | A hook tool with the agreed stages. Install activates the hooks. Monorepos call root scripts only. See [hooks.md](hooks.md) | Hook config files; `git config core.hooksPath`; `prepare` script |
| 8 | Commit convention | The commit-msg stage rejects a message that is not a Conventional Commit | `git hook run commit-msg -- <file with "bad message">` exits non-zero |
| 9 | Lockfile | Committed | `git ls-files` lists the lockfile for the package manager |
| 10 | CI | `.github/workflows/ci.yml` (or the repo's current workflow) runs the same format-check, lint, typecheck and test commands as the hooks, in one job. See [hooks.md](hooks.md#ci) | Read `.github/workflows/` |
| 11 | Cloud setup | `.claude/settings.json` has a SessionStart hook that runs `.claude/hooks/session-start.sh`. The script installs from the lockfile and activates the git hooks, only when `CLAUDE_CODE_REMOTE=true` | Read both files |
| 12 | Git guardrails | `.claude/settings.json` has a PreToolUse Bash hook that runs `.claude/hooks/block-dangerous-git.sh`, and the bundled test passes. See [guardrails.md](guardrails.md) | Run `scripts/test-guardrails.sh` from this skill against the repo's copy |
| 13 | Branch protection | A ruleset on the default branch: block deletion, block force push, require a PR with 0 approvals, require the CI check. No bypass | [guardrails.md](guardrails.md#branch-protection) |
| 14 | Workflow token | Default workflow permission is `read` | `gh api repos/<repo>/actions/permissions/workflow --jq .default_workflow_permissions` |

## Report only

Report these in the done checks. Do not count them as gaps:

- **GitHub issues enabled**: `gh api repos/<repo> --jq .has_issues`. `flow-state:to-spec` and `flow-state:to-slices` need issues. When `false`, offer `gh api -X PATCH repos/<repo> -F has_issues=true`.
- **Auto-fix**: Claude Code's Auto-fix handles CI events after the first green run. It needs the [Claude GitHub App](https://github.com/apps/claude) on the repo. Remind the user; this skill cannot check it.

## Out of scope

`GLOSSARY.md`, `docs/adr/` and the `spec` and `slice` labels are not on the list. `flow-state:domain-modeling` creates the glossary and ADRs when the first term or decision comes up. `flow-state:to-spec` and `flow-state:to-slices` create their labels.
