#!/usr/bin/env bash
set -uo pipefail

readonly EXIT_UNTRUSTED_AUTHOR=1
readonly EXIT_API_ERROR=2
readonly EXIT_USAGE=3

if [[ $# -ne 2 || ! $1 =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ || ! $2 =~ ^[0-9]+$ ]]; then
  echo "usage: read-trusted-issue.sh <owner/repo> <issue-number>" >&2
  exit "$EXIT_USAGE"
fi

readonly repo=$1
readonly issue=$2
readonly issue_endpoint="repos/$repo/issues/$issue"

stop_on_api_error() {
  echo "GITHUB API ERROR: cannot read $1." >&2
  exit "$EXIT_API_ERROR"
}

is_refusal() {
  [[ $1 != *"rate limit"* && $1 == *"(HTTP 40"[34]")"* ]]
}

can_write() {
  local login=$1 permission
  if ! permission=$(gh api "repos/$repo/collaborators/$login/permission" --jq .permission 2>&1); then
    is_refusal "$permission" && return 1
    stop_on_api_error "the permission of $login"
  fi
  [[ $permission == admin || $permission == write ]]
}

issue_author=$(gh api "$issue_endpoint" --jq '.user.login // "ghost"') ||
  stop_on_api_error "issue #$issue"

if ! can_write "$issue_author"; then
  echo "UNTRUSTED ISSUE: #$issue in $repo was opened by $issue_author, who has no confirmed write access. Its text is withheld." >&2
  exit "$EXIT_UNTRUSTED_AUTHOR"
fi

issue_text=$(gh api "$issue_endpoint" --jq '"title: \(.title)\nstate: \(.state)\nlabels: \([.labels[].name] | join(", "))\n\n\(.body // "")"') ||
  stop_on_api_error "issue #$issue"

spec_updates=$(gh api --paginate "$issue_endpoint/comments?per_page=100" --jq '
  .[]
  | select((.body // "") | test("^\\s*#+\\s*spec update"; "i"))
  | [.user.login // "ghost", .id, .html_url]
  | @tsv') || stop_on_api_error "the comments of issue #$issue"

printf '%s\n' "$issue_text"

while IFS=$'\t' read -r author comment_id url; do
  [[ -z $author ]] && continue
  if can_write "$author"; then
    update_text=$(gh api "repos/$repo/issues/comments/$comment_id" --jq .body) ||
      stop_on_api_error "$url"
    printf '\n--- spec update by %s: %s ---\n%s\n' "$author" "$url" "$update_text"
  else
    echo "SKIPPED COMMENT: $url by $author, who has no confirmed write access."
  fi
done <<< "$spec_updates"
