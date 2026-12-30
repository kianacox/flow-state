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

run_with() {
  PATH="$sandbox/$1" "$BASH" "$scripts/test-guardrails.sh" "$scripts/block-dangerous-git.sh" > "$sandbox/$1.log" 2>&1
  echo $? > "$sandbox/$1.exit"
}

cd "$repo_root" || exit 1
run_with without-jq &
run_with with-jq &
wait

failed=0
for tools in without-jq with-jq; do
  echo "-- $tools"
  grep -v '^ok' "$sandbox/$tools.log"
  [[ $(cat "$sandbox/$tools.exit") -eq 0 ]] || failed=1
done
exit "$failed"
