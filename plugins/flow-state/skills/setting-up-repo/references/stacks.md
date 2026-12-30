# Stacks

Per-stack tool choices, the interview's recommended answers, and the minimal scaffold for the new path. Three stacks have full support: Node/TS, Python and Luau. For any other stack, use the [other stacks](#other-stacks) section.

Pin every tool to the latest stable version when you install it. Install with the package manager, so the lockfile records it. Do not copy version numbers from this file.

Every stack exposes the same four **checks**, run from the repo root: **format-check**, **lint**, **typecheck** and **test**. The hooks and CI call these and nothing else.

## Node / TypeScript

| Topic | Recommended answer |
|---|---|
| Package manager | pnpm, with the `packageManager` field set by `corepack use pnpm@latest`. npm when the user prefers it |
| Formatter | Prettier |
| Linter | ESLint flat config with `typescript-eslint` `strictTypeChecked` |
| Tests | Vitest. Tests beside the code as `*.test.ts` |
| Typecheck | `tsc --noEmit` with `strict`, `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes` |
| Hooks | husky + lint-staged + commitlint |

Root scripts in `package.json`:

```json
{
  "scripts": {
    "prepare": "husky",
    "format": "prettier --write .",
    "format:check": "prettier --check .",
    "lint": "eslint .",
    "typecheck": "tsc --noEmit",
    "test": "vitest run"
  }
}
```

**Monorepo** (`pnpm-workspace.yaml`, `workspaces`, `turbo.json` or `nx.json`): keep the same four root scripts. Let them fan out, for example `"lint": "turbo run lint"`. The hooks and CI call only the root scripts.

**Scaffold** (new path):

1. `pnpm init`, then `corepack use pnpm@latest`.
2. `pnpm add -D typescript prettier eslint @eslint/js typescript-eslint vitest husky lint-staged @commitlint/cli @commitlint/config-conventional`.
3. Write `tsconfig.json` (`"strict": true`, `"noEmit": true`, `"module": "nodenext"`, `"include": ["src"]`), `eslint.config.js`, `.prettierrc` (`{}` unless the user chose options), `.gitignore` (`node_modules`, `dist`, `coverage`).
4. Write `src/index.ts` with one small exported function, and `src/index.test.ts` with one passing test.
5. Set `"type": "module"` in `package.json`.

`eslint.config.js`:

```js
import eslint from "@eslint/js";
import tseslint from "typescript-eslint";

export default tseslint.config(
  { ignores: ["dist", "coverage"] },
  eslint.configs.recommended,
  tseslint.configs.strictTypeChecked,
  { languageOptions: { parserOptions: { projectService: true, tsconfigRootDir: import.meta.dirname } } },
);
```

Hook files: see [hooks.md](hooks.md#husky).

## Python

| Topic | Recommended answer |
|---|---|
| Package manager | uv |
| Formatter and linter | Ruff (`ruff format`, `ruff check`), with rule sets `E`, `F`, `I`, `UP`, `B`, `SIM` |
| Tests | pytest. Tests in `tests/` as `test_*.py` |
| Typecheck | mypy `--strict` |
| Hooks | pre-commit framework, run through uv |

The checks:

| Check | Command |
|---|---|
| format-check | `uv run ruff format --check .` |
| lint | `uv run ruff check .` |
| typecheck | `uv run mypy .` |
| test | `uv run pytest` |

**Monorepo** (uv workspace in `pyproject.toml`): run the checks from the workspace root.

**Scaffold** (new path):

1. `uv init --package <name>`.
2. `uv add --dev ruff mypy pytest pre-commit`.
3. Add to `pyproject.toml`:

   ```toml
   [tool.ruff.lint]
   select = ["E", "F", "I", "UP", "B", "SIM"]

   [tool.mypy]
   strict = true

   [tool.pytest.ini_options]
   testpaths = ["tests"]
   ```

4. Write one small function in the package, and `tests/test_<name>.py` with one passing test.
5. `.gitignore`: `.venv`, `__pycache__`, `.mypy_cache`, `.pytest_cache`, `.ruff_cache`.

Hook file: see [hooks.md](hooks.md#pre-commit-framework).

## Luau

| Topic | Recommended answer |
|---|---|
| Toolchain manager | rokit (`rokit.toml`) |
| Formatter | StyLua (`JohnnyMorganz/StyLua`) |
| Linter | selene (`Kampfkarren/selene`) |
| Tests | Lune (`lune-org/lune`) running test scripts in `tests/`, for pure Luau logic. For code that needs the engine, ask the user for the runner |
| Typecheck | `luau-lsp analyze` (`JohnnyMorganz/luau-lsp`) in strict mode (`--!strict` at the top of each file) |
| Hooks | lefthook (`evilmartians/lefthook`), managed by rokit |

Add each tool with `rokit add <owner/repo>`. `rokit.toml` pins the versions; it is the lockfile for this stack.

The checks:

| Check | Command |
|---|---|
| format-check | `stylua --check src tests` |
| lint | `selene src tests` |
| typecheck | `luau-lsp analyze src` (add `--definitions` and `--sourcemap` when the project targets an engine with type definitions) |
| test | `lune run tests/init.luau` |

**Scaffold** (new path):

1. `rokit init`, then `rokit add` each tool above.
2. Write `stylua.toml` (`indent_type = "Tabs"` unless the user chose otherwise), `selene.toml` (`std = "luau"`, or the engine's std).
3. Write `src/` with one small module, and `tests/init.luau` that requires it, checks one result, and calls `error()` on a mismatch so Lune exits non-zero.
4. `.gitignore`: build output and the sourcemap, when the project has them.

Hook file: see [hooks.md](hooks.md#lefthook).

**Cloud:** rokit is not pre-installed. The bundled `session-start.sh` installs it and adds `~/.rokit/bin` to the session `PATH`.

## Other stacks

Use lefthook. Ask the user for the four check commands and the install command. Install lefthook with the stack's own tooling when it offers it (for example, as a dev dependency), or with `go install github.com/evilmartians/lefthook@latest`. Go is pre-installed in cloud sessions. When you use `go install`, add a step to `.claude/hooks/session-start.sh` that runs the install and adds `$(go env GOPATH)/bin` to the session `PATH`, as the script does for rokit.

## Existing repos

Keep the tools the repo has. Add a missing check with the stack's usual tool from the tables above. When the repo uses another tool for the same job (Biome, Black, Flake8, Jest), keep it, and wire its command into the hooks and CI.
