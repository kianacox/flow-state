#!/usr/bin/env bash
set -uo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
readonly script="$repo_root/plugins/flow-state/scripts/retarget-pr.sh"
readonly link_script="$repo_root/plugins/flow-state/scripts/link-prs-as-stack.sh"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export FAKE_GITHUB="$sandbox/github"
failures=0

mkdir "$sandbox/bin"
cat > "$sandbox/bin/gh" <<'FAKE'
#!/usr/bin/env bash
filter=.
method=GET
endpoint=
sent=()
while [[ $# -gt 0 ]]; do
  case $1 in
    api) shift ;;
    -X) method=$2; shift 2 ;;
    -F | -f) sent[${#sent[@]}]=${2#*=}; shift 2 ;;
    --jq) filter=$2; shift 2 ;;
    *) endpoint=${1#repos/acme/web/}; shift ;;
  esac
done
request="$method $endpoint${sent[*]:+ ${sent[*]}}"
[[ $method == GET ]] || echo "$request" >> "$FAKE_GITHUB/writes"

refuse() {
  echo '{"message":"error"}'
  echo "gh: $1" >&2
  exit 1
}
change() {
  jq "$@" "$FAKE_GITHUB/state.json" > "$FAKE_GITHUB/next.json" && mv "$FAKE_GITHUB/next.json" "$FAKE_GITHUB/state.json"
}
state() { jq -r "$@" "$FAKE_GITHUB/state.json" | tr -d '\r'; }

failure="$FAKE_GITHUB/failures/$(tr ' /' '__' <<< "$request")"
planned=
if [[ -s $failure ]]; then
  planned=$(head -n 1 "$failure")
  tail -n +2 "$failure" > "$failure.rest" && mv "$failure.rest" "$failure"
fi
[[ $planned != "refused "* ]] || refuse "${planned#refused }"

readonly PR='. as $all | .prs[] | select(.number == $n)
  | . as $pr | .stack = ([$all.stacks[] | select(.prs | index($pr.number)) | {number}][0])'
readonly STACK='. as $all | .stacks[] | select(.number == $n)
  | {number, pull_requests: [.prs[] as $m | $all.prs[] | select(.number == $m)]}'

case "$method $endpoint" in
  "GET pulls/"*) answer=$(state --argjson n "${endpoint#pulls/}" "$PR") ;;
  "GET stacks/"*) answer=$(state --argjson n "${endpoint#stacks/}" "$STACK") ;;
  "GET git/ref/heads/"*) answer=$(state --arg ref "${endpoint#git/ref/heads/}" '.branches[] | select(. == $ref) | {ref: .}') ;;
  "PATCH pulls/"*)
    number=${endpoint#pulls/}
    [[ $(state --argjson n "$number" "$PR | .stack") == null ]] ||
      refuse "Validation Failed (HTTP 422)"
    change --argjson n "$number" --arg base "${sent[0]}" '(.prs[] | select(.number == $n) | .base.ref) = $base'
    answer=$(state --argjson n "$number" "$PR")
    ;;
  "POST stacks/"*"/unstack")
    number=${endpoint#stacks/}
    change --argjson n "${number%/unstack}" 'del(.stacks[] | select(.number == $n))'
    answer=
    ;;
  "POST stacks")
    members=$(IFS=,; echo "[${sent[*]}]")
    [[ $(state --argjson m "$members" '[.stacks[].prs[]] - ([.stacks[].prs[]] - $m) | length') == 0 ]] ||
      refuse "Pull requests are already part of a stack (HTTP 422)"
    [[ $(state --argjson m "$members" '[$m[] as $n | .prs[] | select(.number == $n)] as $p
      | ($p | length) >= 2 and ([range(1; $p | length) | $p[.].base.ref == $p[. - 1].head.ref] | all)') == true ]] ||
      refuse "Pull requests must form a stack (HTTP 422)"
    change --argjson m "$members" '.stacks += [{number: .next, prs: $m}] | .next += 1'
    answer=$(state --argjson n "$(state '.next - 1')" "$STACK")
    ;;
esac
[[ $planned != "lost "* ]] || refuse "${planned#lost }"
[[ -n $answer || $method == POST ]] || refuse "Not Found (HTTP 404)"
[[ -z $answer ]] || jq -r "$filter" <<< "$answer" | tr -d '\r'
FAKE
chmod +x "$sandbox/bin/gh"
export PATH="$sandbox/bin:$PATH"

pull_request() {
  jq --argjson number "$1" --arg head "$2" --arg base "$3" --arg state "${4:-open}" '.prs += [{
    number: $number, merged_at: (if $state == "merged" then "2026-12-31T00:00:00Z" else null end),
    state: (if $state == "open" then "open" else "closed" end),
    head: {ref: $head, repo: {full_name: "acme/web"}},
    base: {ref: $base, repo: {full_name: "acme/web", default_branch: "main"}}}] | .branches += [$head]' \
    "$FAKE_GITHUB/state.json" > "$FAKE_GITHUB/next.json" && mv "$FAKE_GITHUB/next.json" "$FAKE_GITHUB/state.json"
}

stack() {
  local number=$1
  shift
  jq --argjson number "$number" --argjson prs "$(IFS=,; echo "[$*]")" '.stacks += [{number: $number, prs: $prs}]' \
    "$FAKE_GITHUB/state.json" > "$FAKE_GITHUB/next.json" && mv "$FAKE_GITHUB/next.json" "$FAKE_GITHUB/state.json"
}

github_fails() {
  echo "$2" >> "$FAKE_GITHUB/failures/$(tr ' /' '__' <<< "$1")"
}

start_scenario() {
  scenario=$1
  rm -rf "$FAKE_GITHUB"
  mkdir -p "$FAKE_GITHUB/failures"
  : > "$FAKE_GITHUB/writes"
  echo '{"prs":[],"stacks":[],"branches":["main"],"next":20}' > "$FAKE_GITHUB/state.json"
}

start_with_linked_chain_on_a_merged_branch() {
  start_scenario "$1"
  pull_request 7 a main merged
  pull_request 8 b a
  pull_request 9 c b
  stack 3 8 9
}

retarget() {
  output=$("$BASH" "$script" acme/web "$@" 2>&1)
  exit_code=$?
}

fail() {
  echo "FAIL: $scenario: $1"
  printf '%s\n' "$output" | sed 's/^/    /'
  failures=$((failures + 1))
}

expect_exit() {
  [[ $exit_code -eq $1 ]] || fail "expected exit $1, got $exit_code"
}

expect_report() {
  [[ $output == "$1" ]] || fail "expected the report: $1"
}

expect_no_writes() {
  [[ ! -s $FAKE_GITHUB/writes ]] || fail "expected no writes, got: $(cat "$FAKE_GITHUB/writes")"
}

expect_github() {
  local bases stacks
  bases=$(jq -r '[.prs[] | select(.state == "open") | "#\(.number)>\(.base.ref)"] | join(" ")' "$FAKE_GITHUB/state.json" | tr -d '\r')
  stacks=$(jq -r '[.stacks[] | "\(.prs)"] | join(" ")' "$FAKE_GITHUB/state.json" | tr -d '\r')
  [[ "$bases $stacks" == "$1" ]] || fail "expected GitHub to hold '$1', got '$bases $stacks'"
}

start_scenario "a PR in no stack is retargeted"
pull_request 8 b a
retarget 8 main
expect_exit 0
expect_report "BASE #8: main"
expect_github "#8>main "

start_with_linked_chain_on_a_merged_branch "the bottom PR of a stack is retargeted and its stack is made again"
retarget 8 main
expect_exit 0
expect_report "WAS STACK 3: #8 #9
BASE #8: main
STACK 20: #8 #9"
expect_github "#8>main #9>b [8,9]"

start_scenario "a stack keeps its PRs when the new base is not the default branch"
pull_request 6 z main
pull_request 7 a z merged
pull_request 8 b a
pull_request 9 c b
stack 3 8 9
retarget 8 z
expect_exit 0
expect_github "#6>main #8>z #9>b [8,9]"

start_scenario "a PR from the middle of a stack takes the PRs above it along"
pull_request 7 a main
pull_request 8 b a
pull_request 9 c b
stack 3 7 8 9
retarget 8 main
expect_exit 0
expect_report "WAS STACK 3: #7 #8 #9
BASE #8: main
SINGLE #7: base main
STACK 20: #8 #9"
expect_github "#7>main #8>main #9>b [8,9]"

start_scenario "a merged PR of the stack is left out"
pull_request 7 a main merged
pull_request 8 b a
pull_request 9 c b
stack 3 7 8 9
retarget 8 main
expect_exit 0
expect_github "#8>main #9>b [8,9]"

start_scenario "a PR that GitHub already retargeted is left alone"
pull_request 8 b main
pull_request 9 c b
stack 3 8 9
retarget 8 main
expect_exit 0
expect_no_writes
expect_report "BASE #8: main"

for state in merged closed; do
  start_scenario "a $state PR is not retargeted"
  pull_request 8 b a "$state"
  retarget 8 main
  expect_exit 1
  expect_no_writes
  expect_report "KEPT #8: the PR is not open"
done

start_with_linked_chain_on_a_merged_branch "the stack is not touched when the new base does not exist"
retarget 8 gone
expect_exit 1
expect_no_writes
expect_report "KEPT #8: cannot read the branch gone: Not Found (HTTP 404)"

start_with_linked_chain_on_a_merged_branch "the stack is not touched when it cannot be read"
github_fails "GET stacks/3" "refused Bad Gateway (HTTP 502)"
retarget 8 main
expect_exit 1
expect_no_writes
expect_report "KEPT #8: cannot read stack 3: Bad Gateway (HTTP 502)"

start_scenario "a stack that GitHub would not make again is not touched"
pull_request 7 a main
pull_request 8 b a closed
pull_request 9 c b
stack 3 7 8 9
retarget 7 other
expect_exit 1
retarget 9 main
expect_exit 1
expect_no_writes
expect_report "KEPT #9: stack 3 has a closed PR between its open PRs, so it cannot be linked again"

start_with_linked_chain_on_a_merged_branch "a refused unstack leaves everything as it was"
github_fails "POST stacks/3/unstack" "refused Conflict (HTTP 409)"
retarget 8 main
expect_exit 1
expect_report "WAS STACK 3: #8 #9
KEPT #8: Conflict (HTTP 409)
STACK 3: #8 #9"
expect_github "#8>a #9>b [8,9]"

start_with_linked_chain_on_a_merged_branch "an unstack whose answer is lost still ends in a stack"
github_fails "POST stacks/3/unstack" "lost Bad Gateway (HTTP 502)"
retarget 8 main
expect_exit 0
expect_github "#8>main #9>b [8,9]"

start_with_linked_chain_on_a_merged_branch "the old stack comes back when GitHub refuses the new base"
github_fails "PATCH pulls/8 main" "refused Validation Failed (HTTP 422)"
retarget 8 main
expect_exit 1
expect_report "WAS STACK 3: #8 #9
KEPT #8: Validation Failed (HTTP 422)
STACK 20: #8 #9"
expect_github "#8>a #9>b [8,9]"

start_with_linked_chain_on_a_merged_branch "a retarget whose answer is lost counts"
github_fails "PATCH pulls/8 main" "lost Bad Gateway (HTTP 502)"
retarget 8 main
expect_exit 0
expect_github "#8>main #9>b [8,9]"

start_with_linked_chain_on_a_merged_branch "a link that fails once is tried again"
github_fails "POST stacks 8 9" "refused Bad Gateway (HTTP 502)"
retarget 8 main
expect_exit 0
expect_github "#8>main #9>b [8,9]"

start_with_linked_chain_on_a_merged_branch "a link whose answer is lost is found"
github_fails "POST stacks 8 9" "lost Bad Gateway (HTTP 502)"
retarget 8 main
expect_exit 0
expect_report "WAS STACK 3: #8 #9
BASE #8: main
STACK 20: #8 #9"

start_with_linked_chain_on_a_merged_branch "a stack that GitHub refuses to make again is reported"
github_fails "POST stacks 8 9" "refused Forbidden (HTTP 403)"
github_fails "POST stacks 8 9" "refused Forbidden (HTTP 403)"
retarget 8 main
expect_exit 2
expect_report "WAS STACK 3: #8 #9
BASE #8: main
FAILED #8 #9: Forbidden (HTTP 403)"

start_with_linked_chain_on_a_merged_branch "a stack that may exist is never called failed"
github_fails "POST stacks 8 9" "refused Bad Gateway (HTTP 502)"
github_fails "POST stacks 8 9" "refused Bad Gateway (HTTP 502)"
retarget 8 main
expect_exit 2
expect_report "WAS STACK 3: #8 #9
BASE #8: main
UNKNOWN #8 #9: Bad Gateway (HTTP 502)"

for reason in "Conflict (HTTP 409)" "Pull requests #8, #9 are already part of a stack (HTTP 422)" "Request Timeout (HTTP 408)"; do
  start_with_linked_chain_on_a_merged_branch "a stack that GitHub may have made is unknown: $reason"
  github_fails "POST stacks 8 9" "refused $reason"
  github_fails "POST stacks 8 9" "refused $reason"
  retarget 8 main
  expect_exit 2
  expect_report "WAS STACK 3: #8 #9
BASE #8: main
UNKNOWN #8 #9: $reason"
done

start_with_linked_chain_on_a_merged_branch "after a kept base and a failed link, a second retarget and then a link repair both"
github_fails "PATCH pulls/8 main" "refused Forbidden (HTTP 403)"
github_fails "POST stacks 8 9" "refused Forbidden (HTTP 403)"
github_fails "POST stacks 8 9" "refused Forbidden (HTTP 403)"
retarget 8 main
expect_exit 2
expect_report "WAS STACK 3: #8 #9
KEPT #8: Forbidden (HTTP 403)
FAILED #8 #9: Forbidden (HTTP 403)"
output=$("$BASH" "$link_script" acme/web 8 9 2>&1)
expect_report "FAILED #8 #9: the base of #8 is a, not the default branch main"
retarget 8 main
expect_exit 0
output=$("$BASH" "$link_script" acme/web 8 9 2>&1)
expect_report "STACK 20: #8 #9"
expect_github "#8>main #9>b [8,9]"

for broken_link_script in "exit 7" "exit 0"; do
  start_scenario "a link script that reports nothing leaves the stack state unknown: $broken_link_script"
  pull_request 7 a main
  pull_request 8 b a
  pull_request 9 c b
  stack 3 7 8 9
  mkdir -p "$sandbox/broken"
  cp "$script" "$sandbox/broken/retarget-pr.sh"
  echo "$broken_link_script" > "$sandbox/broken/link-prs-as-stack.sh"
  output=$("$BASH" "$sandbox/broken/retarget-pr.sh" acme/web 8 main 2>&1)
  exit_code=$?
  expect_exit 2
  expect_report "WAS STACK 3: #7 #8 #9
BASE #8: main
UNKNOWN #7 #8 #9: the link script gave no result"
done

for arguments in "" "acme/web 8" "acme 8 main" "acme/web #8 main" "acme/web 8 -x" "acme/web 8 x;id" "acme/web 8 main more"; do
  start_scenario "bad arguments are refused: $arguments"
  output=$("$BASH" "$script" $arguments 2>&1)
  exit_code=$?
  expect_exit 3
  [[ $output == usage:* ]] || fail "expected the usage"
done

if [[ $failures -gt 0 ]]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "all cases passed"
