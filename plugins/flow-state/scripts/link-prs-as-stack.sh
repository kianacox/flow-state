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

numbers=()
heads=()
bases=()
stacks=()
default_branch=
reported=" "

last_error() {
  tr -s '\n' ' ' < "$error_log" | sed -e 's/^gh: //' -e 's/ $//'
}

as_refs() {
  local number refs=
  for number in "$@"; do refs="$refs #$number"; done
  echo "${refs# }"
}

report() {
  local kind=$1 detail=$2
  shift 2
  echo "$kind $(as_refs "$@"): $detail"
  reported="$reported$* "
}

report_stack() {
  local stack=$1
  shift
  echo "STACK $stack: $(as_refs "$@")"
  reported="$reported$* "
}

is_reported() {
  [[ $reported == *" $1 "* ]]
}

read_prs() {
  local number fields state head base stack
  for number in "$@"; do
    if ! fields=$(gh api "repos/$repo/pulls/$number" --jq "$PR_FIELDS" 2> "$error_log"); then
      report FAILED "cannot read #$number: $(last_error)" "$@"
      exit 0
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
    report FAILED "the base of #${numbers[bottom]} is ${bases[bottom]}, not the default branch $default_branch" $chain
  elif [[ $(wc -w <<< "$chain") -eq 1 ]]; then
    report SINGLE "base ${bases[bottom]}" $chain
  elif linked=$(send_prs "repos/$repo/stacks" $chain); then
    report_stack $linked
  else
    report FAILED "$(last_error)" $chain
  fi
}

grow_stack() {
  local bottom=$1 stack=${stacks[$1]} members top i growth= linked
  if ! members=$(gh api "repos/$repo/stacks/$stack" --jq "$OPEN_STACK_PRS" 2> "$error_log"); then
    report FAILED "$(last_error)" "${numbers[bottom]}" $(longest_chain_above "$bottom")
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
    report FAILED "$(last_error)" $growth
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
  [[ -z $unreported ]] || report FAILED "no PR of this chain is based on the default branch" $unreported
}

read_prs $(printf '%s\n' "$@" | sort -nu)
[[ ${#numbers[@]} -gt 0 ]] || exit 0

for i in "${!numbers[@]}"; do
  [[ -z $(pr_below "$i") ]] || continue
  if [[ ${stacks[i]} == none ]]; then
    link_new_stack "$i"
  else
    grow_stack "$i"
  fi
  report_prs_outside "$i"
done
report_loops
exit 0
