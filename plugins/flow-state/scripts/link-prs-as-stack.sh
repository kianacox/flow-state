#!/usr/bin/env bash
set -uo pipefail

readonly EXIT_USAGE=3

stop_on_usage() {
  echo "usage: link-prs-as-stack.sh <owner/repo> <pr-number>..." >&2
  exit "$EXIT_USAGE"
}

[[ $# -ge 2 && $1 =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || stop_on_usage
readonly repo=$1
shift
for argument in "$@"; do
  [[ $argument =~ ^[0-9]+$ ]] || stop_on_usage
done

error_log=$(mktemp)
readonly error_log
trap 'rm -f "$error_log"' EXIT

readonly PR_FIELDS='[
  (if .merged_at then "merged"
   elif .state != "open" then "closed"
   elif .head.repo.full_name != .base.repo.full_name then "from a fork"
   else "open" end),
  .head.ref, .base.ref, .base.repo.default_branch, (.stack.number // "none")
] | @tsv'
readonly OPEN_STACK_PRS='[.pull_requests[] | select(.state == "open") | .number] | join(" ")'
readonly CERTAIN_REFUSAL='\(HTTP (400|401|403|404|422|429)\)$'

numbers=()
heads=()
bases=()
stacks=()
default_branch=
reported=" "

last_error() {
  tr -s '\n' ' ' < "$error_log" | sed -e 's/^gh: //' -e 's/ $//'
}

is_certain_refusal() {
  [[ $1 != *"already part of a stack"* && $1 =~ $CERTAIN_REFUSAL ]]
}

stack_of() {
  local i
  for i in "${!numbers[@]}"; do
    [[ ${numbers[i]} != "$1" || ${stacks[i]} == none ]] || echo "${stacks[i]}"
  done
}

as_refs() {
  local number refs=
  for number in "$@"; do refs="$refs #$number"; done
  echo "${refs# }"
}

as_refs_with_stack() {
  local number stack refs=
  for number in "$@"; do
    stack=$(stack_of "$number")
    refs="$refs #$number${stack:+ (stack $stack)}"
  done
  echo "${refs# }"
}

report() {
  local kind=$1 detail=$2
  shift 2
  echo "$kind $(as_refs_with_stack "$@"): $detail"
  reported="$reported$* "
}

report_stack() {
  local stack=$1
  shift
  echo "STACK $stack: $(as_refs "$@")"
  reported="$reported$* "
}

report_not_linked() {
  local detail=$1 number kind=FAILED
  shift
  for number in "$@"; do
    [[ -z $(stack_of "$number") ]] || kind=UNKNOWN
  done
  report "$kind" "$detail" "$@"
}

report_refusal() {
  local reason
  reason=$(last_error)
  if is_certain_refusal "$reason"; then
    report_not_linked "$reason" "$@"
  else
    report UNKNOWN "$reason" "$@"
  fi
}

is_reported() {
  [[ $reported == *" $1 "* ]]
}

read_prs() {
  local number fields state head base stack unread= reason= unknown=
  for number in "$@"; do
    if ! fields=$(gh api "repos/$repo/pulls/$number" --jq "$PR_FIELDS" 2> "$error_log"); then
      unread="$unread $number"
      reason=$(last_error)
      continue
    fi
    IFS=$'\t' read -r state head base default_branch stack <<< "$fields"
    if [[ $state != open ]]; then
      report SKIPPED "$state" "$number"
      continue
    fi
    numbers+=("$number")
    heads+=("$head")
    bases+=("$base")
    stacks+=("$stack")
  done
  [[ -n $unread ]] || return
  for number in "$@"; do
    is_reported "$number" || unknown="$unknown $number"
  done
  report UNKNOWN "cannot read $(as_refs $unread): $reason" $unknown
  exit 0
}

pr_below() {
  local base=${bases[$1]} i
  for i in "${!numbers[@]}"; do
    if [[ ${heads[i]} == "$base" ]]; then
      echo "$i"
      return
    fi
  done
}

longest_chain_above() {
  local below=$1 i chain longest=
  for i in "${!numbers[@]}"; do
    [[ $(pr_below "$i") == "$below" ]] || continue
    chain="${numbers[i]} $(longest_chain_above "$i")"
    [[ $(wc -w <<< "$chain") -gt $(wc -w <<< "$longest") ]] && longest=$chain
  done
  echo "$longest"
}

send_prs() {
  local endpoint=$1 number fields=()
  shift
  for number in "$@"; do fields+=(-F "pull_requests[]=$number"); done
  gh api -X POST "$endpoint" "${fields[@]}" --jq "\"\\(.number) \" + ($OPEN_STACK_PRS)" 2> "$error_log"
}

link_new_stack() {
  local bottom=$1 chain linked
  chain="${numbers[bottom]} $(longest_chain_above "$bottom")"
  if [[ ${bases[bottom]} != "$default_branch" ]]; then
    report_not_linked "the base of #${numbers[bottom]} is ${bases[bottom]}, not the default branch $default_branch" $chain
  elif [[ $(wc -w <<< "$chain") -eq 1 ]]; then
    report SINGLE "base ${bases[bottom]}" $chain
  elif linked=$(send_prs "repos/$repo/stacks" $chain); then
    report_stack $linked
  else
    report_refusal $chain
  fi
}

grow_stack() {
  local bottom=$1 stack=${stacks[$1]} members top i growth= linked
  if ! members=$(gh api "repos/$repo/stacks/$stack" --jq "$OPEN_STACK_PRS" 2> "$error_log"); then
    report UNKNOWN "$(last_error)" "${numbers[bottom]}" $(longest_chain_above "$bottom")
    return
  fi
  top=${members##* }
  for i in "${!numbers[@]}"; do
    [[ ${numbers[i]} == "$top" ]] && growth=$(longest_chain_above "$i")
  done
  if [[ -z $growth ]]; then
    report_stack "$stack" $members
  elif linked=$(send_prs "repos/$repo/stacks/$stack/add" $growth); then
    report_stack $linked
  else
    report_stack "$stack" $members
    report_refusal $growth
  fi
}

report_prs_outside() {
  local bottom=$1 i
  for i in "${!numbers[@]}"; do
    [[ $(pr_below "$i") == "$bottom" ]] || continue
    is_reported "${numbers[i]}" || report OUTSIDE "base ${bases[i]}" "${numbers[i]}"
    report_prs_outside "$i"
  done
}

report_loops() {
  local number unreported=
  for number in "${numbers[@]}"; do
    is_reported "$number" || unreported="$unreported $number"
  done
  [[ -z $unreported ]] || report_not_linked "no PR of this chain is based on the default branch" $unreported
}

read_prs $(printf '%s\n' "$@" | sort -nu)
[[ ${#numbers[@]} -gt 0 ]] || exit 0

for i in "${!numbers[@]}"; do
  [[ -z $(pr_below "$i") ]] || continue
  if [[ ${stacks[i]} == none ]]; then
    link_new_stack "$i"
  elif ! is_reported "${numbers[i]}"; then
    grow_stack "$i"
  fi
  report_prs_outside "$i"
done
report_loops
exit 0
