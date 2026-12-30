#!/usr/bin/env bash
set -o pipefail

[[ ${CLAUDE_CODE_REMOTE:-} == true ]] || exit 0
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0

STAMP_FILE=$(git rev-parse --git-path flow-state-session-start.sha256 2>/dev/null) || exit 0
readonly STAMP_FILE
readonly INPUT_FILES=(
  .claude/hooks/session-start.sh
  package.json package-lock.json pnpm-lock.yaml yarn.lock
  pyproject.toml uv.lock
  rokit.toml
  lefthook.yml lefthook.yaml .lefthook.yml
  .pre-commit-config.yaml
)

failed_steps=()

report_failure() {
  failed_steps+=("$1")
}

add_to_session_path() {
  [[ -d $1 ]] || return 0
  export PATH="$1:$PATH"
  [[ -n ${CLAUDE_ENV_FILE:-} ]] && echo "export PATH=\"$1:\$PATH\"" >>"$CLAUDE_ENV_FILE"
}

existing_input_files() {
  local file
  for file in "${INPUT_FILES[@]}"; do
    [[ -f $file ]] && printf '%s\n' "$file"
  done
  return 0
}

inputs_unchanged_since_last_run() {
  [[ -f $STAMP_FILE ]] && sha256sum --check --status "$STAMP_FILE" 2>/dev/null
}

save_stamp() {
  existing_input_files | xargs sha256sum >"$STAMP_FILE" 2>/dev/null || rm -f "$STAMP_FILE"
}

install_rokit_tools() {
  [[ -f rokit.toml ]] || return 0
  if ! command -v rokit >/dev/null 2>&1; then
    curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash || report_failure "install rokit"
  fi
  add_to_session_path "$HOME/.rokit/bin"
  rokit install --no-trust-check || report_failure "rokit install"
}

install_node_dependencies() {
  if [[ -f pnpm-lock.yaml ]]; then
    corepack enable >/dev/null 2>&1
    pnpm install --frozen-lockfile || report_failure "pnpm install --frozen-lockfile"
  elif [[ -f yarn.lock ]]; then
    corepack enable >/dev/null 2>&1
    yarn install --immutable || report_failure "yarn install --immutable"
  elif [[ -f package-lock.json ]]; then
    npm ci || report_failure "npm ci"
  fi
}

install_python_dependencies() {
  [[ -f uv.lock ]] || return 0
  uv sync --frozen || report_failure "uv sync --frozen"
}

activate_git_hooks() {
  if [[ -f .pre-commit-config.yaml ]]; then
    local -a pre_commit=(pre-commit)
    [[ -f uv.lock ]] && pre_commit=(uv run pre-commit)
    "${pre_commit[@]}" install --hook-type pre-commit --hook-type commit-msg --hook-type pre-push || report_failure "pre-commit install"
  fi
  if [[ -f lefthook.yml || -f lefthook.yaml || -f .lefthook.yml ]]; then
    if command -v lefthook >/dev/null 2>&1; then
      lefthook install || report_failure "lefthook install"
    elif [[ -f package.json ]]; then
      npx --no-install lefthook install || report_failure "lefthook install"
    else
      report_failure "lefthook install: lefthook is not on PATH"
    fi
  fi
  if [[ -d .githooks ]]; then
    git config core.hooksPath .githooks || report_failure "git config core.hooksPath .githooks"
  fi
}

if inputs_unchanged_since_last_run; then
  [[ -f rokit.toml ]] && add_to_session_path "$HOME/.rokit/bin"
  echo "Session setup: dependencies and git hooks are already installed."
  exit 0
fi

rm -f "$STAMP_FILE"
install_rokit_tools
install_node_dependencies
install_python_dependencies
activate_git_hooks

if [[ ${#failed_steps[@]} -gt 0 ]]; then
  echo "Session setup FAILED for: ${failed_steps[*]}. Run these steps by hand before you commit, or the git hooks will not run."
  exit 0
fi

save_stamp
echo "Session setup: dependencies and git hooks are installed."
