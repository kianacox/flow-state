# Hooks, CI and cloud setup

## Stages

Default stages. The interview can change them (topic 6):

| Stage | Runs | Scope |
|---|---|---|
| pre-commit | format (write, then re-stage) and lint | Staged files only |
| commit-msg | Conventional Commit check | The message |
| pre-push | typecheck and tests | Whole repo, through the root checks |

**Monorepos:** the hooks call root commands only. Do not add per-package hooks.

## Hook tool

| Repo | Tool |
|---|---|
| New repo, any stack | lefthook |
| Existing repo | Keep its tool. See [existing hook tools](#existing-hook-tools) |

Every tool must activate on install, so a fresh clone and a cloud session get the hooks with no extra step past the install line in `AGENTS.md`.

**How lefthook is installed** is an interview answer (topic 6). Offer the options the repo's ecosystem has, for example a dev dependency in its package manager, or a pin in its toolchain manager. Pick one that the lockfile or toolchain file pins, so every clone gets the same version. Pin it to the latest stable version when you install it. Do not copy a version number from memory.

## Conventional Commits

Copy this skill's `scripts/check-commit-msg.sh` to `scripts/check-commit-msg.sh` in the repo, and mark it executable (`git update-index --chmod=+x`). Edit `ALLOWED_TYPES` and `ALLOWED_SCOPES` at its top from interview topic 5 (`|`-separated; empty scopes means any scope). It accepts `Merge`, `Revert`, `fixup!`, `squash!` and `amend!` messages.

Recommended types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Recommended scopes: any, or none. `flow-state:pr` writes PR titles in the same form.

Every hook tool calls this script for the commit-msg stage. When an existing repo already checks messages with another tool, keep that tool, and align its allowed types with topic 5.

## lefthook

`lefthook.yml`. Put the agreed commands in place of the `<...>` parts:

```yaml
pre-commit:
  parallel: true
  commands:
    format:
      glob: "<globs for the source files>"
      run: <format command> {staged_files}
      stage_fixed: true
    lint:
      glob: "<globs for the source files>"
      run: <lint command> {staged_files}

commit-msg:
  commands:
    conventional-commit:
      run: bash scripts/check-commit-msg.sh {1}

pre-push:
  commands:
    typecheck:
      run: <typecheck command>
    test:
      run: <test command>
```

When a format or lint command cannot take a file list, drop `{staged_files}` and `glob`, and run it on the whole repo.

Activate with `lefthook install`, run through the agreed install (for example, through the package manager's run command). When the ecosystem has a post-install script, call `lefthook install` from it, so the install line activates the hooks. Else put it in the `AGENTS.md` install line, after the dependency install.

## Existing hook tools

Keep the tool and its files. Add only the missing stages. Each stage calls the root checks, and the commit-msg stage calls `scripts/check-commit-msg.sh` unless the repo already checks messages.

| Tool | Found by | Add a stage | Activation |
|---|---|---|---|
| lefthook | `lefthook.yml`, `lefthook.yaml`, `.lefthook.yml` | A block as [above](#lefthook) | `lefthook install` |
| husky | `.husky/` | A file `.husky/<stage>` holding the command. commit-msg: `bash scripts/check-commit-msg.sh "$1"` | The `prepare` script in `package.json` runs `husky`. The package manager's install runs it |
| pre-commit framework | `.pre-commit-config.yaml` | A `repo: local` hook with `stages: [<stage>]`. For pre-push hooks, set `pass_filenames: false` and `always_run: true`. commit-msg: `entry: scripts/check-commit-msg.sh`, `language: script`. Set `default_install_hook_types: [pre-commit, commit-msg, pre-push]` and `default_stages: [pre-commit]` | `pre-commit install`, run through the repo's Python environment |
| Raw hooks | `git config core.hooksPath`, `.githooks/` | A bash script `.githooks/<stage>` that calls the root checks, marked executable with `git update-index --chmod=+x` | `git config core.hooksPath .githooks` |

## Prove the hooks

1. Make a commit with a Conventional message. pre-commit and commit-msg must pass.
2. Run the commit-msg hook on a bad message. It must fail:

   ```sh
   printf 'bad message\n' > <scratch>/bad-msg.txt
   git hook run commit-msg -- <scratch>/bad-msg.txt
   ```

3. Run `git hook run pre-push`. It must pass.

`git hook run` needs git 2.36 or later. It honours `core.hooksPath`, so it works with every tool above.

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
      <setup steps>
      - run: <install from the lockfile>
      - run: <format-check>
      - run: <lint>
      - run: <typecheck>
      - run: <test>
```

- **Setup steps:** the ecosystem's official setup action, or the toolchain manager's, with its dependency cache turned on. Use the latest major version of each action.
- **Install:** the package manager's locked install, which fails when the lockfile is out of step with the manifest. Use the same command as the cloud setup.
- CI does not need lefthook. It runs the checks directly.

## Cloud setup

Cloud sessions start from a fresh clone with nothing installed for the repo. The SessionStart hook runs the install that interview topic 1 agreed, then activates the git hooks.

Copy this skill's `scripts/session-start.sh` to `.claude/hooks/session-start.sh`, and mark it executable (`git update-index --chmod=+x`). Set the values at its top:

| Value | Holds |
|---|---|
| `INSTALL_COMMAND` | The agreed install, as one shell command: the toolchain install, then the locked dependency install. When it needs more than one line, write it to `.claude/hooks/install.sh` and set `INSTALL_COMMAND="bash .claude/hooks/install.sh"` |
| `ACTIVATE_HOOKS_COMMAND` | The agreed activation, for example `lefthook install` through the package manager. Leave it empty when the install already activates the hooks |
| `SESSION_PATH_DIRS` | Folders the install puts tools in that are not on `PATH`, for example a toolchain manager's `bin` folder. Write each as `"$HOME/<path>"`, in double quotes. Empty when none |
| `INSTALL_INPUTS` | Every file the install reads: the lockfile, the manifest, the toolchain file, the hook config, and `.claude/hooks/install.sh` when present. Keep `.claude/hooks/session-start.sh` first |

The script exits at once unless `CLAUDE_CODE_REMOTE=true`. In a cloud session, it adds `SESSION_PATH_DIRS` to the session `PATH`, runs the two commands, and prints one line. Claude reads that line as session context. A failed command shows as `Session setup FAILED for: <command>`, and the script still exits 0, so the session starts. When every file in `INSTALL_INPUTS` is unchanged since the last good run, it skips the commands.

Prove it before you commit: run `CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$PWD" bash .claude/hooks/session-start.sh` from the repo root. It must print `Session setup: dependencies and git hooks are installed.`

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

Cloud sessions pre-install common language runtimes and package managers, plus git and gh. A tool that is not pre-installed must come from the agreed install. The install needs network access to the hosts it downloads from. The default **Limited** network level allows the common package registries. A toolchain download from another host may need the user to allow that host in the environment settings; say so in the report.
