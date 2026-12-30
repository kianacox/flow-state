#!/usr/bin/env bash
set -o pipefail

readonly EXIT_BLOCK=2

if [[ $# -ne 1 ]]; then
  echo "usage: test-guardrails.sh <path-to-block-dangerous-git.sh>" >&2
  exit 3
fi

readonly hook=$1
origin_head=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
default_branch=${origin_head#origin/}
default_branch=${default_branch:-main}
readonly default_branch

results_dir=$(mktemp -d)
trap 'rm -rf "$results_dir"' EXIT
readonly results_dir
readonly MAX_PARALLEL_CASES=8
case_count=0

payload_for() {
  local command=$1
  command=${command//\\/\\\\}
  command=${command//\"/\\\"}
  command=${command//$'\n'/\\n}
  printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$command"
}

check_exit_code() {
  local expected=$1 label=${2//$'\n'/ } payload=$3 status
  printf '%s' "$payload" | CLAUDE_PROJECT_DIR=$PWD bash "$hook" 2>/dev/null
  status=$?
  if [[ $status -eq $expected ]]; then
    echo "ok      $label"
  else
    echo "FAIL    expected exit $expected, got $status: $label"
  fi
}

start_case() {
  case_count=$((case_count + 1))
  check_exit_code "$@" >"$results_dir/$(printf '%03d' "$case_count")" &
  [[ $((case_count % MAX_PARALLEL_CASES)) -ne 0 ]] || wait
}

expect_blocked() {
  start_case "$EXIT_BLOCK" "blocked: $1" "$(payload_for "$1")"
}

expect_allowed() {
  start_case 0 "allowed: $1" "$(payload_for "$1")"
}

expect_payload_blocked() {
  start_case "$EXIT_BLOCK" "blocked payload: $1" "$1"
}

readonly d=$default_branch

expect_blocked "git push --force origin $d"
expect_blocked "git push -f origin $d"
expect_blocked "git push origin $d --force-with-lease"
expect_blocked "git push --force-with-lease=$d:abc123 origin $d"
expect_blocked "git push origin +$d"
expect_blocked "git push --force origin HEAD:$d"
expect_blocked "git push --force origin feature:refs/heads/$d"
expect_blocked "git push --force --all origin"
expect_blocked "git push --mirror origin"
expect_blocked "git push origin --delete $d"
expect_blocked "git push origin -d $d"
expect_blocked "git push origin :$d"
expect_blocked "git branch -D $d"
expect_blocked "git branch -d $d"
expect_blocked "git branch --delete --force $d"
expect_blocked "git reset --hard"
expect_blocked "git reset --hard origin/$d"
expect_blocked "git clean -f"
expect_blocked "git clean -fd"
expect_blocked "git clean -xdf"
expect_blocked "git clean --force"
expect_blocked "git -C ../other push --force origin $d"
expect_blocked "git status && git reset --hard HEAD~1"
expect_blocked "cd repo; git push -f origin $d"

expect_blocked 'git -C "my dir" reset --hard'
expect_blocked "git -C 'my dir' push -f origin $d"
expect_blocked 'git -C "C:\new" reset --hard'
expect_blocked $'git reset \\\n --hard'
expect_blocked 'echo `git reset --hard`'
expect_blocked 'echo $(git reset --hard)'
expect_blocked 'bash -c "git reset --hard"'
expect_blocked '\git reset --hard'
expect_blocked 'git reset --h\ard'
expect_blocked 'g""it reset --hard'
expect_blocked "git reset --har"
expect_blocked "git clean --forc"
expect_blocked "git push --mirr origin"
expect_blocked "git push origin --del $d"
expect_blocked "git --config-env a=B reset --hard"
expect_blocked "git --attr-source HEAD reset --hard"
expect_blocked "git push -f origin heads/$d"
expect_blocked "git push origin +heads/$d"
expect_blocked "git push -f origin $d>/dev/null"
expect_blocked "git push -f origin $d 2>&1"
expect_blocked "git status >/dev/null;git reset --hard"
expect_blocked "git push --force origin 'refs/heads/*'"
expect_blocked "git push origin '+refs/heads/*:refs/heads/*'"
expect_blocked "git push --force"
expect_blocked "git push --force 2>/dev/null"
expect_blocked "git push --force-with-lease origin"
expect_blocked "git push -f origin HEAD"
expect_blocked "git push -f origin @"
expect_blocked $'Set-Location C:\\repo\\\ngit reset --hard'
expect_blocked $'# files are in C:\\repo\\\ngit reset --hard'
expect_blocked $'g\\\nit reset --hard'
expect_payload_blocked ''
expect_payload_blocked 'not json'
expect_payload_blocked '{"tool_name":"Bash","tool_input":{}}'
expect_payload_blocked '{"tool_name":"PowerShell","tool_input":{"command":"git reset --hard"}}'
expect_payload_blocked '{"tool_input":{"command":"git status \u0026\u0026 git reset --hard"}}'

if [[ -z $origin_head ]]; then
  echo "note    origin/HEAD is not set. Run: git remote set-head origin --auto"
  expect_blocked "git push --force origin main"
  expect_blocked "git push --force origin master"
fi

expect_allowed "git push"
expect_allowed "git push origin HEAD"
expect_allowed "git push -f origin feature/main"
expect_allowed "git push -f origin 12-14-add-filter 2>/dev/null"
expect_allowed 'git push --force-with-lease origin 12-14-add-filter *> $null'
expect_allowed 'git branch -d old-feature *> $null'
expect_allowed "git push origin 'refs/heads/*'"
expect_allowed 'git commit -m "fix: keep the list order"'
expect_allowed "git push --force-with-lease origin 12-14-add-filter"
expect_allowed "git push --force-with-lease=12-14-add-filter:abc123 origin 12-14-add-filter"
expect_allowed "git push --force origin 12-14-add-filter"
expect_allowed "git push -u origin 12-14-add-filter"
expect_allowed "git push origin $d"
expect_allowed "git push origin --delete 12-14-add-filter"
expect_allowed "git branch -D 12-14-add-filter"
expect_allowed "git branch -d old-feature"
expect_allowed "git reset --soft HEAD~1"
expect_allowed "git reset HEAD file.txt"
expect_allowed "git clean -n"
expect_allowed "git clean -dn"
expect_allowed "git status"
expect_allowed "git log --oneline -5"
expect_allowed "git fetch origin $d"
expect_allowed "npm test"

wait
cat "$results_dir"/*
failures=$(cat "$results_dir"/* | grep -c '^FAIL')

echo
if [[ $failures -gt 0 ]]; then
  echo "$failures case(s) failed"
  exit 1
fi
echo "all cases passed"
