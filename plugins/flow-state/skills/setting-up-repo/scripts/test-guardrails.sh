#!/usr/bin/env bash
set -o pipefail

readonly EXIT_BLOCK=2

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "usage: test-guardrails.sh <path-to-block-dangerous-git.sh> [default-branch]" >&2
  exit 3
fi

readonly hook=$1
default_branch=${2:-}
if [[ -z $default_branch ]]; then
  origin_head=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
  default_branch=${origin_head#origin/}
  default_branch=${default_branch:-main}
fi
readonly default_branch

failures=0

run_hook() {
  printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1" | bash "$hook" 2>/dev/null
}

expect_blocked() {
  run_hook "$1"
  local status=$?
  if [[ $status -eq $EXIT_BLOCK ]]; then
    echo "ok      blocked: $1"
  else
    echo "FAIL    expected block, got exit $status: $1"
    failures=$((failures + 1))
  fi
}

expect_allowed() {
  run_hook "$1"
  local status=$?
  if [[ $status -eq 0 ]]; then
    echo "ok      allowed: $1"
  else
    echo "FAIL    expected allow, got exit $status: $1"
    failures=$((failures + 1))
  fi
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

echo
if [[ $failures -gt 0 ]]; then
  echo "$failures case(s) failed"
  exit 1
fi
echo "all cases passed"
