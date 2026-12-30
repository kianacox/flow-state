#!/usr/bin/env bash
set -euo pipefail

captured_names=()

step() {
  printf '\n>>> %s\n' "$1"
  read -r -p "    [Enter when done] " _
}

capture() {
  local name="$1" question="$2" answer
  printf '\n>>> %s\n' "$question"
  read -r -p "    > " answer
  printf -v "$name" '%s' "$answer"
  captured_names+=("$name")
}

print_captured() {
  local name
  printf '\n--- Captured ---\n'
  for name in ${captured_names[@]+"${captured_names[@]}"}; do
    printf '%s=%s\n' "$name" "${!name}"
  done
}

step "Open <app URL> and go to <page where the bug shows>."

capture SYMPTOM_SEEN "Do <action that triggers the bug>. Did <expected symptom> happen? (y/n)"

capture SYMPTOM_DETAILS "Paste what you saw (error text, wrong value), or 'none':"

print_captured
