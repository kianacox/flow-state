#!/usr/bin/env bash
set -uo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
readonly script="$repo_root/plugins/flow-state/scripts/link-prs-as-stack.sh"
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
sent=
while [[ $# -gt 0 ]]; do
  case $1 in
    api) shift ;;
    -X) method=$2; shift 2 ;;
    -F) sent="$sent ${2#pull_requests\[\]=}"; shift 2 ;;
    --jq) filter=$2; shift 2 ;;
    *) endpoint=$1; shift ;;
  esac
done
[[ $method == GET ]] || echo "$method $endpoint$sent" >> "$FAKE_GITHUB/writes"
answer="$FAKE_GITHUB/$endpoint/$method"
if [[ -f $answer.error ]]; then
  echo '{"message":"error"}'
  echo "gh: $(cat "$answer.error")" >&2
  exit 1
fi
if [[ ! -f $answer.json ]]; then
  echo '{"message":"Not Found","status":"404"}'
  echo 'gh: Not Found (HTTP 404)' >&2
  exit 1
fi
jq -r "$filter" "$answer.json" | tr -d '\r'
FAKE
chmod +x "$sandbox/bin/gh"
export PATH="$sandbox/bin:$PATH"

respond() {
  mkdir -p "$FAKE_GITHUB/$2"
  printf '%s' "$3" > "$FAKE_GITHUB/$2/$1.json"
}

refuse() {
  mkdir -p "$FAKE_GITHUB/$2"
  rm -f "$FAKE_GITHUB/$2/$1.json"
  printf '%s' "$3" > "$FAKE_GITHUB/$2/$1.error"
}

pull_request() {
  local number=$1 head=$2 base=$3 stack=${4:-null} state=${5:-open} merged_at=${6:-null} head_repo=${7:-acme/web}
  [[ $stack == null ]] || stack="{\"number\":$stack,\"position\":1,\"size\":2,\"base\":{\"ref\":\"main\"}}"
  [[ $merged_at == null ]] || merged_at="\"$merged_at\""
  respond GET "repos/acme/web/pulls/$number" "{\"number\":$number,\"state\":\"$state\",\"merged_at\":$merged_at,
    \"head\":{\"ref\":\"$head\",\"repo\":{\"full_name\":\"$head_repo\"}},
    \"base\":{\"ref\":\"$base\",\"repo\":{\"full_name\":\"acme/web\",\"default_branch\":\"main\"}},
    \"stack\":$stack}"
}

stack_json() {
  local number=$1 members= pr
  shift
  for pr in "$@"; do
    members="$members${members:+,}{\"number\":$pr,\"state\":\"open\",\"merged_at\":null}"
  done
  printf '{"number":%s,"open":true,"base":{"ref":"main"},"pull_requests":[%s]}' "$number" "$members"
}

github_creates() { respond POST repos/acme/web/stacks "$(stack_json "$@")"; }
github_has() { respond GET "repos/acme/web/stacks/$1" "$(stack_json "$@")"; }
github_adds() { respond POST "repos/acme/web/stacks/$1/add" "$(stack_json "$@")"; }

start_scenario() {
  scenario=$1
  rm -rf "$FAKE_GITHUB"
  mkdir -p "$FAKE_GITHUB"
  : > "$FAKE_GITHUB/writes"
}

link() {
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

expect_writes() {
  local writes
  writes=$(cat "$FAKE_GITHUB/writes")
  [[ $writes == "$1" ]] || fail "expected the writes '$1', got '$writes'"
}

start_scenario "a chain is linked from the bottom up, whatever order the PRs are given in"
pull_request 7 c b
pull_request 8 a main
pull_request 9 b a
github_creates 3 8 9 7
link 7 8 9
expect_exit 0
expect_writes "POST repos/acme/web/stacks 8 9 7"
expect_report "STACK 3: #8 #9 #7"

start_scenario "where a stack branches, the longest chain is linked and the others are listed with their base"
pull_request 7 a main
pull_request 8 b a
pull_request 9 c a
pull_request 10 d c
pull_request 11 e b
pull_request 12 f d
github_creates 3 7 9 10 12
link 7 8 9 10 11 12
expect_writes "POST repos/acme/web/stacks 7 9 10 12"
expect_report "STACK 3: #7 #9 #10 #12
OUTSIDE #8: base a
OUTSIDE #11: base b"

start_scenario "a PR on its own is not linked"
pull_request 7 a main
link 7
expect_exit 0
expect_writes ""
expect_report "SINGLE #7: base main"

start_scenario "separate stacks are linked on their own"
pull_request 7 a main
pull_request 8 b a
pull_request 9 c main
pull_request 10 d c
respond POST repos/acme/web/stacks "$(stack_json 3 7 8)"
link 7 8 9 10
expect_writes "POST repos/acme/web/stacks 7 8
POST repos/acme/web/stacks 9 10"

start_scenario "a repeated run changes nothing"
pull_request 7 a main 3
pull_request 8 b a 3
pull_request 9 c a
github_has 3 7 8
link 7 8 9
expect_exit 0
expect_writes ""
expect_report "STACK 3: #7 #8
OUTSIDE #9: base a"

start_scenario "a chain that grew is added to its stack"
pull_request 7 a main 3
pull_request 8 b a 3
pull_request 9 c b
pull_request 10 d c
pull_request 11 e b
github_has 3 7 8
github_adds 3 7 8 9 10
link 7 8 9 10 11
expect_writes "POST repos/acme/web/stacks/3/add 9 10"
expect_report "STACK 3: #7 #8 #9 #10
OUTSIDE #11: base b"

start_scenario "an existing stack is kept when another branch grows longer than it"
pull_request 7 a main 3
pull_request 8 b a 3
pull_request 9 c a
pull_request 10 d c
github_has 3 7 8
link 7 8 9 10
expect_writes ""
expect_report "STACK 3: #7 #8
OUTSIDE #9: base a
OUTSIDE #10: base c"

start_scenario "a merged PR is skipped, and the rest of its stack still grows"
pull_request 7 a main 3 closed 2026-12-31T00:00:00Z
pull_request 8 b main 3
pull_request 9 c b
respond GET repos/acme/web/stacks/3 '{"number":3,"open":true,"pull_requests":[{"number":7,"state":"closed","merged_at":"2026-12-31T00:00:00Z"},{"number":8,"state":"open","merged_at":null}]}'
respond POST repos/acme/web/stacks/3/add '{"number":3,"open":true,"pull_requests":[{"number":7,"state":"closed","merged_at":"2026-12-31T00:00:00Z"},{"number":8,"state":"open","merged_at":null},{"number":9,"state":"open","merged_at":null}]}'
link 7 8 9
expect_writes "POST repos/acme/web/stacks/3/add 9"
expect_report "SKIPPED #7: merged
STACK 3: #8 #9"

start_scenario "a chain whose base is not the default branch is not linked"
pull_request 7 a main null closed 2026-12-31T00:00:00Z
pull_request 8 b a
pull_request 9 c b
link 7 8 9
expect_exit 0
expect_writes ""
expect_report "SKIPPED #7: merged
FAILED #8 #9: the base of #8 is a, not the default branch main"

start_scenario "a fork PR is never linked, whatever its branch is called"
pull_request 7 a main
pull_request 8 b a null open null stranger/web
pull_request 9 c main null closed
link 7 8 9
expect_writes ""
expect_report "SKIPPED #8: from a fork
SKIPPED #9: closed
SINGLE #7: base main"

start_scenario "a refused link is reported with GitHub's reason and never fails the run"
pull_request 7 a main
pull_request 8 b a
pull_request 9 c a
pull_request 10 d main
pull_request 11 e d
refuse POST repos/acme/web/stacks "Invalid request.

Not available. (HTTP 422)"
link 7 8 9 10 11
expect_exit 0
expect_report "FAILED #7 #8: Invalid request. Not available. (HTTP 422)
OUTSIDE #9: base a
FAILED #10 #11: Invalid request. Not available. (HTTP 422)"

start_scenario "a refused addition leaves the stack reported as it is"
pull_request 7 a main 3
pull_request 8 b a 3
pull_request 9 c b
github_has 3 7 8
refuse POST repos/acme/web/stacks/3/add "Validation Failed (HTTP 422)"
link 7 8 9
expect_exit 0
expect_report "STACK 3: #7 #8
FAILED #9: Validation Failed (HTTP 422)"

start_scenario "an unreadable stack leaves its PRs in an unknown state, not unlinked"
pull_request 7 a main 3
pull_request 8 b a 3
refuse GET repos/acme/web/stacks/3 "Bad Gateway (HTTP 502)"
link 7 8
expect_exit 0
expect_writes ""
expect_report "UNKNOWN #7 (stack 3) #8 (stack 3): Bad Gateway (HTTP 502)"

start_scenario "nothing is linked while a PR is unreadable, because the longest chain is unknown"
pull_request 7 a main
pull_request 8 b a
refuse GET repos/acme/web/pulls/9 "Bad Gateway (HTTP 502)"
link 7 8 9
expect_exit 0
expect_writes ""
expect_report "UNKNOWN #7 #8 #9: cannot read #9: Bad Gateway (HTTP 502)"

start_scenario "PRs whose bases form a loop are reported"
pull_request 7 a b
pull_request 8 b a
link 7 8
expect_exit 0
expect_report "FAILED #7 #8: no PR of this chain is based on the default branch"

start_scenario "an unreadable PR keeps the stacks and skips that the other PRs gave"
pull_request 6 z main null closed 2026-12-31T00:00:00Z
refuse GET repos/acme/web/pulls/7 "Bad Gateway (HTTP 502)"
pull_request 8 b a 3
link 6 7 8
expect_writes ""
expect_report "SKIPPED #6: merged
UNKNOWN #7 #8 (stack 3): cannot read #7: Bad Gateway (HTTP 502)"

for error in "Bad Gateway (HTTP 502)" "error connecting to api.github.com" "Pull requests #7, #8 are already part of a stack (HTTP 422)"; do
  start_scenario "a new link that GitHub may have made is unknown: $error"
  pull_request 7 a main
  pull_request 8 b a
  refuse POST repos/acme/web/stacks "$error"
  link 7 8
  expect_exit 0
  expect_report "UNKNOWN #7 #8: $error"
done

start_scenario "an addition that clashes with another change is unknown"
pull_request 7 a main 3
pull_request 8 b a 3
pull_request 9 c b
github_has 3 7 8
refuse POST repos/acme/web/stacks/3/add "Conflict (HTTP 409)"
link 7 8 9
expect_report "STACK 3: #7 #8
UNKNOWN #9: Conflict (HTTP 409)"

start_scenario "a chain that holds linked PRs is never called unlinked"
pull_request 7 a gone
pull_request 8 b a 4
pull_request 9 c b 4
link 7 8 9
expect_writes ""
expect_report "UNKNOWN #7 #8 (stack 4) #9 (stack 4): the base of #7 is gone, not the default branch main"

start_scenario "a PR outside the chain shows the stack it is in"
pull_request 7 a main 3
pull_request 8 b a 3
pull_request 9 c a 4
pull_request 10 d c 4
github_has 3 7 8
link 7 8 9 10
expect_writes ""
expect_report "STACK 3: #7 #8
OUTSIDE #9 (stack 4): base a
OUTSIDE #10 (stack 4): base c"

start_scenario "a stack with a closed PR in the middle is reported once"
pull_request 7 a main 3
pull_request 8 b a 3 closed
pull_request 9 c b 3
github_has 3 7 9
link 7 8 9
expect_writes ""
expect_report "SKIPPED #8: closed
STACK 3: #7 #9"

for arguments in "" "acme/web" "acme 7" "acme/web 7;id" "acme/web #7"; do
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
