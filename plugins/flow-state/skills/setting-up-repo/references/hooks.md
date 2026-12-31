# Hooks, CI and cloud setup

## Stages

Default stages. The interview can change them (topic 6):

| Stage | Runs | Scope |
|---|---|---|
| pre-commit | format (write, then re-stage), then lint, in that order | Staged files only |
| commit-msg | Conventional Commit check | The message |
| pre-push | typecheck and tests | Whole repo, through the root checks |

**Monorepos:** the hooks call root commands only. Do not add per-package hooks.

## Hooks and CI

One rule decides what each stage runs:

- **pre-commit** runs the same tools as CI, on the staged files only. A root command often runs on the whole repo and cannot take a file list, so pre-commit may call the tool directly with the same config. When the tool cannot take a file list either, run the root command.
- **pre-push** and **CI** run the root commands. **commit-msg** runs the root message check, `scripts/check-commit-msg.sh` (or the repo's own message check).

Check the hooks against CI by this rule. Do not expect the pre-commit lines to match the CI lines word for word.

## Hook tool

| Repo | Tool |
|---|---|
| New repo, any stack | lefthook |
| Existing repo with no hook tool | lefthook |
| Existing repo with a hook tool | Keep its tool. See [existing hook tools](#existing-hook-tools) |

The hook tool is not a choice for the interview. Topic 6 asks only how lefthook is installed and activated.

Every tool must activate on install, so a fresh clone and a cloud session get the hooks with no extra step past the install line in `AGENTS.md`.

**How lefthook is installed** is an interview answer (topic 6). Offer the options the repo's ecosystem has, for example a dev dependency in its package manager, or a pin in its toolchain manager. Pick one that the lockfile or toolchain file pins, so every clone gets the same version. Pin it to the newest version that satisfies the other tools' peer ranges. Tell the user when you hold it back from its newest version. Do not copy a version number from memory.

## Conventional Commits

Copy this skill's `scripts/check-commit-msg.sh` to `scripts/check-commit-msg.sh` in the repo. Edit `ALLOWED_TYPES` and `ALLOWED_SCOPES` at its top from interview topic 5 (`|`-separated; empty scopes means any scope). It accepts `Merge`, `Revert`, `fixup!`, `squash!` and `amend!` messages.

Then run `git add scripts/check-commit-msg.sh`, and after it `git update-index --chmod=+x scripts/check-commit-msg.sh`. Keep this order for every script you mark executable: `update-index` changes only a file that is already in the index.

Recommended types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Recommended scopes: any, or none. `flow-state:pr` writes PR titles in the same form.

Every hook tool calls this script for the commit-msg stage. When an existing repo already checks messages with another tool, keep that tool, and align its allowed types with topic 5.

## lefthook

`lefthook.yml`. Put the agreed commands in place of the `<...>` parts. The `jobs:` key needs lefthook 1.10.0 or later. On an older pinned lefthook, use the same steps under the `commands:` key:

```yaml
pre-commit:
  piped: true
  jobs:
    - name: format
      glob: "<globs for the source files>"
      run: <format command> {staged_files}
      stage_fixed: true
    - name: lint
      glob: "<globs for the source files>"
      run: <lint command> {staged_files}

commit-msg:
  jobs:
    - name: conventional-commit
      run: bash scripts/check-commit-msg.sh {1}

pre-push:
  piped: true
  jobs:
    - name: typecheck
      run: <typecheck command>
    - name: test
      run: <test command>
```

- Do not set `parallel: true` on pre-commit. The formatter writes the files that the linter reads, so format must finish before lint starts. `piped: true` runs the jobs in order and stops at the first failure. lefthook rejects a hook that sets both.
- When a format or lint command cannot take a file list, drop `{staged_files}` and `glob`, and run it on the whole repo.

### Install and activate lefthook

Package-manager builds of lefthook can run their own post-install step. For example, the npm package runs `lefthook install` after install, and writes a sample `lefthook.yml` when none exists. It skips this step when `CI` is set, and newer package managers can block or warn about install scripts. So do not depend on it:

1. Write `lefthook.yml` before you add the lefthook package. When the install wrote a sample `lefthook.yml`, replace it with the template above.
2. Activate the hooks through the ecosystem's explicit install hook. For example, with npm, add a root `prepare` script that runs `lefthook install`. When the ecosystem has no such hook, put `lefthook install` in the `AGENTS.md` install line, after the dependency install.
3. List `.git/hooks/`. Remove each hook file that `lefthook.yml` does not define, for example a stray `prepare-commit-msg`. Keep the `*.sample` files.

## Existing hook tools

Keep the tool and its files. Add only the missing stages. Each stage runs what [Hooks and CI](#hooks-and-ci) gives it, and the commit-msg stage calls `scripts/check-commit-msg.sh` unless the repo already checks messages.

| Tool | Found by | Add a stage | Activation |
|---|---|---|---|
| lefthook | `lefthook.yml`, `lefthook.yaml`, `.lefthook.yml` | A block as [above](#lefthook) | `lefthook install` |
| husky | `.husky/` | A file `.husky/<stage>` holding the command. commit-msg: `bash scripts/check-commit-msg.sh "$1"` | The `prepare` script in `package.json` runs `husky`. The package manager's install runs it |
| pre-commit framework | `.pre-commit-config.yaml` | A `repo: local` hook with `stages: [<stage>]`. For pre-push hooks, set `pass_filenames: false` and `always_run: true`. commit-msg: `entry: scripts/check-commit-msg.sh`, `language: script`. Set `default_install_hook_types: [pre-commit, commit-msg, pre-push]` and `default_stages: [pre-commit]` | `pre-commit install`, run through the repo's Python environment |
| Raw hooks | `git config core.hooksPath`, `.githooks/` | A bash script `.githooks/<stage>` that runs what [Hooks and CI](#hooks-and-ci) gives the stage. Run `git add` on it, then `git update-index --chmod=+x` | `git config core.hooksPath .githooks` |

## Prove the hooks

1. Make a commit with a Conventional message. pre-commit and commit-msg must pass.
2. Run the commit-msg hook on a bad message. It must fail, and its output must not hold `cannot find a hook named commit-msg`. That text means the hook is not installed:

   ```sh
   printf 'bad message\n' > <scratch>/bad-msg.txt
   git hook run commit-msg -- <scratch>/bad-msg.txt
   ```

3. Prove that a lint failure blocks the commit. Write a probe file that the lint glob matches, with an error the linter reports and the formatter does not fix (for example, an unused variable). Stage it, and commit it:

   ```sh
   git add <probe file>
   git commit -m "test: lint probe"
   ```

   The commit must fail with the linter's error. Then run `git restore --staged <probe file>` and delete the probe file. When the commit passes, the pre-commit stage is broken: fix it before you go on.

4. Run `git hook run pre-push`. It must pass.

`git hook run` needs git 2.36 or later. It honours `core.hooksPath`, so it works with every tool above.

## CI

One workflow, `.github/workflows/ci.yml`, with one job named `ci`. The job runs the four root checks, as in [Hooks and CI](#hooks-and-ci). The branch-protection ruleset requires this check by name. On the existing path, when a workflow already runs the checks, align its commands and keep its file and job name; use that job's name in the ruleset.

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
      - uses: actions/checkout@<commit sha> # <tag>
      <setup steps>
      - run: <install from the lockfile>
      - run: <format-check>
      - run: <lint>
      - run: <typecheck>
      - run: <test>
```

- **Runner:** `ubuntu-latest` is a default. The user can change it.
- **Action versions:** pin each action to a full commit SHA, with its tag as a comment. A tag can move to other code; a SHA cannot. Look both up; do not copy them from memory. Get the tag with `gh api repos/<owner>/<action>/releases/latest --jq .tag_name` (for example `repos/actions/checkout`), then its SHA with `gh api repos/<owner>/<action>/commits/<tag> --jq .sha`.
- **Setup steps:** the ecosystem's official setup action, or the toolchain manager's. Its dependency cache is optional; turn it on when the setup action has one.
- **Install:** the package manager's locked install, which fails when the lockfile is out of step with the manifest. Use the same command as the cloud setup.
- CI does not need lefthook. It runs the checks directly.

## Cloud setup

Cloud sessions start from a fresh clone with nothing installed for the repo. The SessionStart hook runs the install that interview topic 1 agreed, then activates the git hooks.

**Toolchain:** cloud sessions pre-install common runtimes. The agreed install (topic 1) says which one the session uses: the pre-installed runtime, or a pinned version from the repo's toolchain file (for example a runtime version file). When it is the pinned version, the install starts with the toolchain install.

Copy this skill's `scripts/session-start.sh` to `.claude/hooks/session-start.sh`, and set the values at its top. Then run `git add .claude/hooks/session-start.sh`, and after it `git update-index --chmod=+x .claude/hooks/session-start.sh`:

| Value | Holds |
|---|---|
| `INSTALL_COMMAND` | The agreed install, as one shell command: the toolchain install, then the locked dependency install. When it needs more than one line, write it to `.claude/hooks/install.sh` and set `INSTALL_COMMAND="bash .claude/hooks/install.sh"` |
| `ACTIVATE_HOOKS_COMMAND` | The agreed activation, for example `lefthook install` through the package manager. Leave it empty when the install already activates the hooks |
| `SESSION_PATH_DIRS` | Folders the install puts tools in that are not on `PATH`, for example a toolchain manager's `bin` folder. Write each as `"$HOME/<path>"`, in double quotes. Empty when none |
| `INSTALL_INPUTS` | Every file the install reads: the lockfile, the manifest, the toolchain file, the hook config, and `.claude/hooks/install.sh` when present. Keep `.claude/hooks/session-start.sh` first |

The script exits at once unless `CLAUDE_CODE_REMOTE=true`. In a cloud session, it adds `SESSION_PATH_DIRS` to the session `PATH`, runs the two commands, and prints one line on stdout. Claude reads stdout as session context, so the commands' own output goes to the log `.git/flow-state-session-start.log`, never to stdout. A failed command shows as `Session setup FAILED for: <command>`, with the log path, and the script still exits 0, so the session starts. When every file in `INSTALL_INPUTS` is unchanged since the last good run, it skips the commands.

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
