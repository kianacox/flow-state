#!/usr/bin/env bash
set -uo pipefail

readonly EXIT_BASE_KEPT=1
readonly EXIT_STACK_NOT_RESTORED=2
readonly EXIT_USAGE=3

if [[ $# -ne 3 || ! $1 =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ || ! $2 =~ ^[0-9]+$ || ! $3 =~ ^[A-Za-z0-9_][A-Za-z0-9._/-]*$ ]]; then
  echo "usage: retarget-pr.sh <owner/repo> <pr-number> <new-base>" >&2
  exit "$EXIT_USAGE"
fi
readonly repo=$1 pr=$2 new_base=$3
script_folder=$(cd "$(dirname "$0")" && pwd)
readonly script_folder

error_log=$(mktemp)
readonly error_log
trap 'rm -f "$error_log"' EXIT

readonly PR_FIELDS='[.state, .base.ref, (.stack.number // "none")] | @tsv'
readonly OPEN_PRS='[.pull_requests[] | select(.state == "open")]'
readonly OPEN_NUMBERS="$OPEN_PRS | map(.number) | join(\" \")"
readonly CAN_BE_LINKED="$OPEN_PRS | . as \$prs | [range(1; length) | \$prs[.].base.ref == \$prs[. - 1].head.ref] | all"
readonly CERTAIN_REFUSAL='\(HTTP (400|401|403|404|422|429)\)$'

last_error() {
  tr -s '\n' ' ' < "$error_log" | sed -e 's/^gh: //' -e 's/ $//'
}

is_certain_refusal() {
  [[ $1 != *"already part of a stack"* && $1 =~ $CERTAIN_REFUSAL ]]
}

as_refs() {
  local number refs=
  for number in "$@"; do refs="$refs #$number"; done
  echo "${refs# }"
}

keep_base() {
  echo "KEPT #$pr: $1"
}

read_pr() {
  local fields
  fields=$(gh api "repos/$repo/pulls/$pr" --jq "$PR_FIELDS" 2> "$error_log") || return
  IFS=$'\t' read -r state base stack <<< "$fields"
}

open_members() {
  gh api "repos/$repo/stacks/$1" --jq "$OPEN_NUMBERS" 2> "$error_log"
}

link_again() {
  local attempt number reason found fields=()
  [[ $# -ge 2 ]] || return 0
  for number in "$@"; do fields+=(-F "pull_requests[]=$number"); done
  for attempt in 1 2; do
    if found=$(gh api -X POST "repos/$repo/stacks" "${fields[@]}" --jq .number 2> "$error_log"); then
      echo "STACK $found: $(as_refs "$@")"
      return 0
    fi
    reason=$(last_error)
    if ! read_pr; then
      echo "UNKNOWN $(as_refs "$@"): $reason"
      return 1
    fi
    [[ $stack != none ]] || continue
    if [[ $(open_members "$stack") == "$*" ]]; then
      echo "STACK $stack: $(as_refs "$@")"
      return 0
    fi
    echo "UNKNOWN $(as_refs "$@"): #$pr is in stack $stack: $reason"
    return 1
  done
  if is_certain_refusal "$reason"; then
    echo "FAILED $(as_refs "$@"): $reason"
  else
    echo "UNKNOWN $(as_refs "$@"): $reason"
  fi
  return 1
}

link_as_new_chains() {
  local report
  if ! report=$("$BASH" "$script_folder/link-prs-as-stack.sh" "$repo" "$@") || [[ -z $report ]]; then
    echo "UNKNOWN $(as_refs "$@"): the link script gave no result"
    return 1
  fi
  echo "$report"
  ! grep -qE '^(FAILED|UNKNOWN) ' <<< "$report"
}

change_base() {
  local reason
  if gh api -X PATCH "repos/$repo/pulls/$pr" -f base="$new_base" --jq .base.ref > /dev/null 2> "$error_log"; then
    echo "BASE #$pr: $new_base"
    return 0
  fi
  reason=$(last_error)
  if read_pr && [[ $base == "$new_base" ]]; then
    echo "BASE #$pr: $new_base"
    return 0
  fi
  keep_base "$reason"
  return 1
}

if ! read_pr; then
  keep_base "cannot read the PR: $(last_error)"
  exit "$EXIT_BASE_KEPT"
fi
if [[ $state != open ]]; then
  keep_base "the PR is not open"
  exit "$EXIT_BASE_KEPT"
fi
if [[ $base == "$new_base" ]]; then
  echo "BASE #$pr: $new_base"
  exit 0
fi
if ! gh api "repos/$repo/git/ref/heads/$new_base" --jq .ref > /dev/null 2> "$error_log"; then
  keep_base "cannot read the branch $new_base: $(last_error)"
  exit "$EXIT_BASE_KEPT"
fi
if [[ $stack == none ]]; then
  change_base || exit "$EXIT_BASE_KEPT"
  exit 0
fi

old_stack=$stack
if ! members=$(open_members "$old_stack") ||
  ! can_be_linked=$(gh api "repos/$repo/stacks/$old_stack" --jq "$CAN_BE_LINKED" 2> "$error_log"); then
  keep_base "cannot read stack $old_stack: $(last_error)"
  exit "$EXIT_BASE_KEPT"
fi
if [[ $can_be_linked != true ]]; then
  keep_base "stack $old_stack has a closed PR between its open PRs, so it cannot be linked again"
  exit "$EXIT_BASE_KEPT"
fi

echo "WAS STACK $old_stack: $(as_refs $members)"
if ! gh api -X POST "repos/$repo/stacks/$old_stack/unstack" > /dev/null 2> "$error_log"; then
  reason=$(last_error)
  if ! read_pr; then
    keep_base "$reason"
    echo "UNKNOWN $(as_refs $members): cannot read #$pr after the unstack"
    exit "$EXIT_STACK_NOT_RESTORED"
  fi
  if [[ $stack != none ]]; then
    keep_base "$reason"
    echo "STACK $stack: $(as_refs $members)"
    exit "$EXIT_BASE_KEPT"
  fi
fi

if ! change_base; then
  link_again $members || exit "$EXIT_STACK_NOT_RESTORED"
  exit "$EXIT_BASE_KEPT"
fi
if [[ ${members%% *} == "$pr" ]]; then
  link_again $members || exit "$EXIT_STACK_NOT_RESTORED"
else
  link_as_new_chains $members || exit "$EXIT_STACK_NOT_RESTORED"
fi
