#!/usr/bin/env bash
set -uo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
readonly script="$repo_root/plugins/flow-state/skills/fixing-ci/scripts/wait-for-checks.sh"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT

mkdir "$sandbox/bin"
cat > "$sandbox/bin/date" <<'FAKE'
#!/usr/bin/env bash
cat "$SCENARIO/clock"
FAKE
cat > "$sandbox/bin/sleep" <<'FAKE'
#!/usr/bin/env bash
echo $(($(cat "$SCENARIO/clock") + $1)) > "$SCENARIO/clock"
FAKE
cat > "$sandbox/bin/gh" <<'FAKE'
#!/usr/bin/env bash
while [[ $# -gt 0 ]]; do
  case $1 in
    --jq) filter=$2; shift 2 ;;
    repos/*) endpoint=${1%%\?*}; shift ;;
    *) shift ;;
  esac
done
now=$(cat "$SCENARIO/clock")
newest=
for response in "$SCENARIO/${endpoint##*/}".*; do
  starts_at=${response##*.}
  [[ -f $response && $starts_at -le $now && $starts_at -ge ${newest:-0} ]] && newest=$starts_at
done
if [[ -z $newest ]]; then
  echo '{"message":"Server Error"}'
  exit 1
fi
jq -r "$filter" "$SCENARIO/${endpoint##*/}.$newest" | tr -d '\r'
FAKE
chmod +x "$sandbox/bin/"*
export PATH="$sandbox/bin:$PATH"

check() {
  printf '{"name":"%s","status":"%s","conclusion":%s,"html_url":"https://ci.test/run"}' "$1" "$2" "$3"
}
passed() { check "$1" completed '"success"'; }
failed() { check "$1" completed '"failure"'; }
skipped() { check "$1" completed '"skipped"'; }
running() { check "$1" in_progress null; }

checks_at() {
  local starts_at=$1 joined
  shift
  joined=$(IFS=,; echo "$*")
  printf '{"check_runs":[%s]}' "$joined" > "$SCENARIO/check-runs.$starts_at"
}

run_scenario() {
  local name=$1 expected_exit=$2 expected_text=$3 set_up=$4
  export SCENARIO="$sandbox/$set_up"
  mkdir "$SCENARIO"
  echo 0 > "$SCENARIO/clock"
  echo '{"statuses":[]}' > "$SCENARIO/status.0"
  "$set_up"
  local output exit_code
  output=$("$BASH" "$script" acme/web abc123 300 2>&1)
  exit_code=$?
  if [[ $exit_code -eq $expected_exit && $output == *"$expected_text"* ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name: expected exit $expected_exit with '$expected_text', got exit $exit_code"
    printf '%s\n' "$output" | sed 's/^/    /'
  fi
}

all_pass() { checks_at 0 "$(passed lint)" "$(passed "unit tests")"; }
one_fails() { checks_at 0 "$(passed lint)" "$(failed "unit tests")"; }
one_is_skipped() { checks_at 0 "$(passed lint)" "$(skipped "docs site")"; }
nothing_reports() { checks_at 0; }
one_never_ends() { checks_at 0 "$(running build)"; }
one_registers_late() {
  checks_at 0 "$(passed preview)"
  checks_at 50 "$(passed preview)" "$(running build)"
  checks_at 100 "$(passed preview)" "$(failed build)"
}
one_registers_after_the_minimum_wait() {
  checks_at 0
  checks_at 70 "$(passed preview)"
  checks_at 90 "$(passed preview)" "$(failed build)"
}
github_is_down() { rm "$SCENARIO/status.0"; }

{
  run_scenario "every check passed" 0 "result: green" all_pass &
  run_scenario "a failed check is listed" 1 $'FAILED\tunit tests\thttps://ci.test/run' one_fails &
  run_scenario "a skipped check is listed by name" 0 $'SKIPPED\tdocs site\thttps://ci.test/run\nresult: green' one_is_skipped &
  run_scenario "no checks is not green" 4 "result: no-checks" nothing_reports &
  run_scenario "a check that never ends is a timeout" 2 $'PENDING\tbuild' one_never_ends &
  run_scenario "a check that registers late still counts" 1 "result: failed" one_registers_late &
  run_scenario "green needs two equal polls" 1 "result: failed" one_registers_after_the_minimum_wait &
  run_scenario "an API failure is a timeout, not green" 2 "result: timeout" github_is_down &
  wait
} > "$sandbox/results"

cat "$sandbox/results"
if grep -q '^FAIL' "$sandbox/results"; then
  exit 1
fi
echo "all cases passed"
