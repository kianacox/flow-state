#!/usr/bin/env bash
set -o pipefail

readonly INSTALL_COMMAND=""
readonly ACTIVATE_HOOKS_COMMAND=""
readonly SESSION_PATH_DIRS=()
readonly INSTALL_INPUTS=(
  .claude/hooks/session-start.sh
)

[[ ${CLAUDE_CODE_REMOTE:-} == true ]] || exit 0
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0

STAMP_FILE=$(git rev-parse --git-path flow-state-session-start.sha256 2>/dev/null) || exit 0
LOG_FILE=$(git rev-parse --git-path flow-state-session-start.log 2>/dev/null) || exit 0
readonly STAMP_FILE LOG_FILE

failed_steps=()

report_failure() {
  failed_steps+=("$1")
}

add_dirs_to_session_path() {
  local dir
  for dir in "${SESSION_PATH_DIRS[@]}"; do
    export PATH="$dir:$PATH"
    [[ -n ${CLAUDE_ENV_FILE:-} ]] && echo "export PATH=\"$dir:\$PATH\"" >>"$CLAUDE_ENV_FILE"
  done
  return 0
}

existing_install_inputs() {
  local file
  for file in "${INSTALL_INPUTS[@]}"; do
    [[ -f $file ]] && printf '%s\n' "$file"
  done
  return 0
}

inputs_unchanged_since_last_run() {
  [[ -f $STAMP_FILE ]] && sha256sum --check --status "$STAMP_FILE" 2>/dev/null
}

save_stamp() {
  existing_install_inputs | xargs sha256sum >"$STAMP_FILE" 2>/dev/null || rm -f "$STAMP_FILE"
}

run_step() {
  [[ -n $1 ]] || return 0
  bash -c "$1" </dev/null >>"$LOG_FILE" 2>&1 || report_failure "$1"
}

if [[ -z $INSTALL_COMMAND && -z $ACTIVATE_HOOKS_COMMAND ]]; then
  echo "Session setup FAILED: INSTALL_COMMAND and ACTIVATE_HOOKS_COMMAND are empty in .claude/hooks/session-start.sh. Install the dependencies and activate the git hooks by hand before you commit."
  exit 0
fi

add_dirs_to_session_path

if inputs_unchanged_since_last_run; then
  echo "Session setup: dependencies and git hooks are already installed."
  exit 0
fi

rm -f "$STAMP_FILE"
: >"$LOG_FILE"
run_step "$INSTALL_COMMAND"
run_step "$ACTIVATE_HOOKS_COMMAND"

if [[ ${#failed_steps[@]} -gt 0 ]]; then
  echo "Session setup FAILED for: ${failed_steps[*]}. Their output is in $LOG_FILE. Run these steps by hand before you commit, or the git hooks will not run."
  exit 0
fi

save_stamp
echo "Session setup: dependencies and git hooks are installed."
