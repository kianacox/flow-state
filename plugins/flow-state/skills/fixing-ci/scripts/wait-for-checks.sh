#!/usr/bin/env bash
set -uo pipefail

readonly EXIT_GREEN=0
readonly EXIT_FAILED=1
readonly EXIT_TIMEOUT=2
readonly EXIT_USAGE=3
readonly EXIT_NO_CHECKS=4

readonly POLL_SECONDS=20
readonly MINIMUM_WAIT_SECONDS=60
readonly NO_CHECKS_GRACE_SECONDS=120
readonly DEFAULT_TIMEOUT_SECONDS=1800

print_usage() {
  echo "usage: wait-for-checks.sh <owner/repo> <sha> [timeout-seconds]" >&2
}

if [[ $# -lt 2 || $# -gt 3 ]]; then
  print_usage
  exit "$EXIT_USAGE"
fi

readonly repo=$1
readonly sha=$2
readonly timeout_seconds=${3:-$DEFAULT_TIMEOUT_SECONDS}

if [[ ! $repo =~ ^[^/]+/[^/]+$ || ! $timeout_seconds =~ ^[0-9]+$ ]]; then
  print_usage
  exit "$EXIT_USAGE"
fi

fetch_check_runs() {
  gh api --paginate "repos/$repo/commits/$sha/check-runs?per_page=100" --jq '
    .check_runs[]
    | [
        (if .status != "completed" then "pending"
         elif .conclusion == "skipped" then "skipped"
         elif (.conclusion == "success" or .conclusion == "neutral") then "passed"
         else "failed" end),
        .name,
        (.html_url // "")
      ]
    | @tsv'
}

fetch_commit_statuses() {
  gh api --paginate "repos/$repo/commits/$sha/status?per_page=100" --jq '
    .statuses[]
    | [
        (if .state == "pending" then "pending"
         elif .state == "success" then "passed"
         else "failed" end),
        .context,
        (.target_url // "")
      ]
    | @tsv'
}

passed_count=0
skipped_count=0
failed_count=0
pending_count=0
skipped_lines=()
failed_lines=()
pending_lines=()

tally_checks() {
  local check_lines=$1
  passed_count=0
  skipped_count=0
  failed_count=0
  pending_count=0
  skipped_lines=()
  failed_lines=()
  pending_lines=()

  local state name url
  while IFS=$'\t' read -r state name url; do
    [[ -z $state ]] && continue
    url=${url%$'\r'}
    case $state in
      passed) passed_count=$((passed_count + 1)) ;;
      skipped)
        skipped_count=$((skipped_count + 1))
        skipped_lines+=("SKIPPED	$name	$url")
        ;;
      failed)
        failed_count=$((failed_count + 1))
        failed_lines+=("FAILED	$name	$url")
        ;;
      *)
        pending_count=$((pending_count + 1))
        pending_lines+=("PENDING	$name	$url")
        ;;
    esac
  done <<< "$check_lines"
}

print_summary() {
  local result=$1
  echo "commit: $sha"
  echo "passed: $passed_count  skipped: $skipped_count  failed: $failed_count  pending: $pending_count"
  local line
  for line in ${failed_lines[@]+"${failed_lines[@]}"} ${pending_lines[@]+"${pending_lines[@]}"} ${skipped_lines[@]+"${skipped_lines[@]}"}; do
    echo "$line"
  done
  echo "result: $result"
}

started_at=$(date +%s)
previous_checks=

while true; do
  elapsed=$(($(date +%s) - started_at))

  if check_runs=$(fetch_check_runs) && commit_statuses=$(fetch_commit_statuses); then
    current_checks=$(printf '%s\n%s\n' "$check_runs" "$commit_statuses" | sort)
    tally_checks "$current_checks"
    total_count=$((passed_count + skipped_count + failed_count + pending_count))

    if [[ $total_count -eq 0 && $elapsed -ge $NO_CHECKS_GRACE_SECONDS ]]; then
      print_summary "no-checks"
      exit "$EXIT_NO_CHECKS"
    fi

    if [[ $total_count -gt 0 && $pending_count -eq 0 && $elapsed -ge $MINIMUM_WAIT_SECONDS && $current_checks == "$previous_checks" ]]; then
      if [[ $failed_count -gt 0 ]]; then
        print_summary "failed"
        exit "$EXIT_FAILED"
      fi
      print_summary "green"
      exit "$EXIT_GREEN"
    fi
    previous_checks=$current_checks
  else
    echo "GitHub API call failed after ${elapsed}s; retrying." >&2
  fi

  if [[ $elapsed -ge $timeout_seconds ]]; then
    print_summary "timeout"
    exit "$EXIT_TIMEOUT"
  fi

  sleep "$POLL_SECONDS"
done
