# Hooks, CI and cloud setup

## Stages

Default stages. The interview can change them (topic 6):

| Stage | Runs | Scope |
|---|---|---|
| pre-commit | format (write, then re-stage) and lint | Staged files only |
| commit-msg | Conventional Commit check | The message |
| pre-push | typecheck and tests | Whole repo, through the root checks |

**Monorepos:** the hooks call root scripts only. Do not add per-package hooks.

**Tool per stack:**

| Repo | Tool |
|---|---|
| New Node/TS | husky + lint-staged + commitlint |
| New Python | pre-commit framework |
| New Luau, any other new stack | lefthook |
| Existing repo | Keep its tool: husky, pre-commit, lefthook, or raw `.githooks` with `core.hooksPath` |

Every tool must activate on install, so a fresh clone and a cloud session get the hooks with no extra step.

## Conventional Commits

Write the allowed types and scopes from interview topic 5 into the commit-msg check. Recommended types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Recommended scopes: any, or none. `flow-state:pr` writes PR titles in the same form.

For lefthook and raw `.githooks`, copy this skill's `scripts/check-commit-msg.sh` to `scripts/check-commit-msg.sh` in the repo. Edit `ALLOWED_TYPES` and `ALLOWED_SCOPES` at its top (`|`-separated; empty scopes means any scope). It accepts `Merge`, `Revert`, `fixup!` and `squash!` messages.

## husky

`prepare: "husky"` in `package.json` activates the hooks on install. Run `pnpm exec husky init` once, then replace the files. Use the repo's package manager in place of `pnpm`.

`.husky/pre-commit`:

```sh
pnpm exec lint-staged
```

`.husky/commit-msg`:

```sh
pnpm exec commitlint --edit "$1"
```

`.husky/pre-push`:

```sh
pnpm typecheck && pnpm test
```

`.lintstagedrc.json`:

```json
{
  "*": "prettier --ignore-unknown --write",
  "*.{ts,tsx,js,mjs,cjs}": "eslint --fix"
}
```

`commitlint.config.js` (with `"type": "module"`):

```js
export default {
  extends: ["@commitlint/config-conventional"],
  rules: {
    "type-enum": [2, "always", ["feat", "fix", "docs", "style", "refactor", "perf", "test", "build", "ci", "chore", "revert"]],
  },
};
```

Add `"scope-enum": [2, "always", [<scopes>]]` when the user chose fixed scopes.

## pre-commit framework

Activate with `uv run pre-commit install --hook-type pre-commit --hook-type commit-msg --hook-type pre-push`. The cloud script runs it. Locally, tell the user to run it once after clone, and put it in the `AGENTS.md` install line.

`.pre-commit-config.yaml`:

```yaml
default_install_hook_types: [pre-commit, commit-msg, pre-push]
default_stages: [pre-commit]
repos:
  - repo: local
    hooks:
      - id: ruff-format
        name: ruff format
        entry: uv run ruff format
        language: system
        types: [python]
      - id: ruff-check
        name: ruff check
        entry: uv run ruff check --fix
        language: system
        types: [python]
      - id: conventional-commit
        name: conventional commit
        entry: scripts/check-commit-msg.sh
        language: script
        stages: [commit-msg]
      - id: mypy
        name: mypy
        entry: uv run mypy .
        language: system
        pass_filenames: false
        always_run: true
        stages: [pre-push]
      - id: pytest
        name: pytest
        entry: uv run pytest
        language: system
        pass_filenames: false
        always_run: true
        stages: [pre-push]
```

`default_stages` keeps the format and lint hooks off the other stages. Copy `scripts/check-commit-msg.sh` from this skill as described above, and `git update-index --chmod=+x scripts/check-commit-msg.sh`.

## lefthook

Activate with `lefthook install`. The cloud script runs it.

`lefthook.yml` (Luau example; swap in the stack's commands):

```yaml
pre-commit:
  parallel: true
  commands:
    format:
      glob: "*.{lua,luau}"
      run: stylua {staged_files}
      stage_fixed: true
    lint:
      glob: "*.{lua,luau}"
      run: selene {staged_files}

commit-msg:
  commands:
    conventional-commit:
      run: bash scripts/check-commit-msg.sh {1}

pre-push:
  commands:
    typecheck:
      run: luau-lsp analyze src
    test:
      run: lune run tests/init.luau
```

## Raw `.githooks`

Keep the repo's scripts. Add the missing stages as `.githooks/pre-commit`, `.githooks/commit-msg` and `.githooks/pre-push`, each a bash script that calls the root checks. Mark each executable with `git update-index --chmod=+x`. Activation is `git config core.hooksPath .githooks`; the cloud script runs it, and the `AGENTS.md` install line tells people to run it.

## Prove the hooks

1. Make a commit with a Conventional message. pre-commit and commit-msg must pass.
2. Run the commit-msg hook on a bad message. It must fail:

   ```sh
   printf 'bad message\n' > <scratch>/bad-msg.txt
   git hook run commit-msg -- <scratch>/bad-msg.txt
   ```

3. Run `git hook run pre-push`. It must pass.

`git hook run` needs git 2.36 or later. It honours `core.hooksPath`, so it works with husky and raw `.githooks` too.

## CI

One workflow, `.github/workflows/ci.yml`, with one job named `ci`. The job runs the four checks with the same commands as the hooks. The branch-protection ruleset requires this check by name. On the existing path, when a workflow already runs the checks, align its commands and keep its file and job name; use that job's name in the ruleset.

```yaml
name: ci

on:
  pull_request:
  push:
    branches: [<default branch>]

permissions:
  contents: read

jobs:
  ci:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      <setup steps for the stack>
      - run: <install from the lockfile>
      - run: <format-check>
      - run: <lint>
      - run: <typecheck>
      - run: <test>
```

Setup steps. Use the latest major version of each action:

- **Node with pnpm:** `pnpm/action-setup` (reads `packageManager`), then `actions/setup-node` with `node-version: lts/*` and `cache: pnpm`. Install: `pnpm install --frozen-lockfile`. With npm: `actions/setup-node` with `cache: npm`, then `npm ci`.
- **Python with uv:** `astral-sh/setup-uv`. Install: `uv sync --frozen`.
- **Luau with rokit:**

  ```yaml
  - run: curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
  - run: echo "$HOME/.rokit/bin" >> "$GITHUB_PATH"
  - run: rokit install --no-trust-check
    env:
      GITHUB_TOKEN: ${{ github.token }}
  ```

- **Other stacks:** the stack's official setup action, then the user's install command.

## Cloud setup

Copy this skill's `scripts/session-start.sh` to `.claude/hooks/session-start.sh`, and mark it executable (`git update-index --chmod=+x`). It exits at once unless `CLAUDE_CODE_REMOTE=true`. In a cloud session it:

1. installs rokit when `rokit.toml` exists, and adds `~/.rokit/bin` to the session `PATH`;
2. installs from the lockfile it finds (`pnpm install --frozen-lockfile`, `yarn install --immutable`, `npm ci`, `uv sync --frozen`);
3. activates the git hooks (husky through `prepare`, `pre-commit install` for all three stages, `lefthook install`, or `core.hooksPath .githooks`);
4. skips all of this on resume when the lockfiles and configs are unchanged.

It prints one line. Claude reads it as session context, so a failed step is visible. Add lines for any stack the script does not cover.

Add the hook to `.claude/settings.json`. Merge into existing `hooks`; keep every other setting:

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/session-start.sh"
          }
        ]
      }
    ]
  }
}
```

Cloud sessions pre-install Node, npm, pnpm, yarn, Python, uv, pip, Go, Rust, git, gh and jq. The install needs network access to the registries; the default **Limited** level allows the common ones.
