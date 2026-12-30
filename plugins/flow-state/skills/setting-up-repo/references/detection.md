# Detection hints

How to read a repo's stack and its current tools from its files. This file holds no tool picks. The repo's files decide what it uses. For a missing tool, the user decides in the interview.

## The four checks

Every repo exposes four **checks**, run from the repo root: **format-check**, **lint**, **typecheck** and **test**. CI and pre-push call these root commands. pre-commit runs the same tools on the staged files only ([hooks.md](hooks.md#hooks-and-ci)). When the stack has no type checker, the typecheck check does not apply; say so in the gap table.

## Ecosystem and package manager

The lockfile names the package manager. When there is no lockfile, the manifest names the ecosystem, and the package manager is an interview question.

| File | Means |
|---|---|
| `package.json` | JavaScript or TypeScript. Its `packageManager` field names the package manager when set |
| `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `bun.lock`, `bun.lockb` | npm, pnpm, yarn, bun |
| `pyproject.toml`, `setup.py`, `requirements*.txt` | Python |
| `uv.lock`, `poetry.lock`, `pdm.lock`, `Pipfile.lock` | uv, Poetry, PDM, Pipenv |
| `go.mod`, `go.sum` | Go modules |
| `Cargo.toml`, `Cargo.lock` | Rust, Cargo |
| `Gemfile.lock`, `composer.lock`, `mix.lock`, `pubspec.lock` | Bundler, Composer, Mix, Pub |
| `*.csproj`, `*.sln`, `packages.lock.json` | .NET |
| `pom.xml`, `build.gradle*`, `gradle.lockfile` | Maven, Gradle |

**Toolchain managers** pin the tool versions, and often act as the lockfile: `.tool-versions`, `mise.toml`, `rokit.toml`, `aftman.toml`, `foreman.toml`, `.nvmrc`, `.node-version`, `.python-version`, `rust-toolchain.toml`. When one is present, the install for cloud sessions starts with it.

When the repo matches no row, read its README and build files, then ask in the interview.

## Existing commands

Look in this order. The first place that has a command for a check is the source of truth:

1. Manifest scripts or tasks: `package.json` `scripts`, `[tool.*]` and `[project.scripts]` in `pyproject.toml`, and the like.
2. A task runner at the root: `Makefile`, `justfile`, `Taskfile.yml`, `mise.toml` tasks.
3. The `run:` steps in `.github/workflows/*.yml`.
4. The current hook config (see [hooks.md](hooks.md#existing-hook-tools)).
5. `CONTRIBUTING.md`, `README.md`, `AGENTS.md`, `CLAUDE.md`.

A tool is configured when it has a config file at the root, or a section in the manifest. Run each command once. A command that fails before your change is a finding for the gap table, not something to fix silently.

When two places give different commands for the same check, report it as `differs` in the gap table.

## Monorepo

These mark a monorepo: `pnpm-workspace.yaml`, a `workspaces` field in `package.json`, `turbo.json`, `nx.json`, `lerna.json`, `[tool.uv.workspace]` in `pyproject.toml`, `[workspace]` in `Cargo.toml`, `go.work`.

In a monorepo, the four checks are root commands that fan out to the packages. The hooks and CI call only these root commands. When a root command is missing, add one that uses the repo's workspace tool to fan out.
