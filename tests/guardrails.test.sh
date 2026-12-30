#!/usr/bin/env bash
set -uo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
readonly scripts="$repo_root/plugins/flow-state/skills/setting-up-repo/scripts"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT

provide_tools() {
  local dir=$1 tool
  shift
  mkdir "$dir"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$BASH" > "$dir/bash"
  for tool in "$@"; do
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$tool")" > "$dir/$tool"
  done
  chmod +x "$dir"/*
}

provide_tools "$sandbox/without-jq" cat git grep mktemp rm sed tr
provide_tools "$sandbox/with-jq" cat git grep jq mktemp rm sed tr

readonly develop_repo="$sandbox/develop-repo"
git init -q "$develop_repo"
git -C "$develop_repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop

run_with() {
  local tools=$1 repo=$2 result=$3
  cd "$repo" || return
  PATH="$sandbox/$tools" "$BASH" "$scripts/test-guardrails.sh" "$scripts/block-dangerous-git.sh" > "$sandbox/$result.log" 2>&1
  echo $? > "$sandbox/$result.exit"
}

run_with without-jq "$repo_root" main-without-jq &
run_with with-jq "$repo_root" main-with-jq &
run_with with-jq "$develop_repo" develop-with-jq &
wait

failed=0
for result in main-without-jq main-with-jq develop-with-jq; do
  echo "-- $result"
  grep -v '^ok' "$sandbox/$result.log"
  [[ $(cat "$sandbox/$result.exit") -eq 0 ]] || failed=1
done
exit "$failed"
