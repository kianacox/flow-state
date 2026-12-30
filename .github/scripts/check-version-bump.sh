#!/usr/bin/env bash
set -euo pipefail

base_ref="${1:?usage: check-version-bump.sh <base-ref>}"
manifest_path="plugins/flow-state/.claude-plugin/plugin.json"

if git diff --quiet "$base_ref"...HEAD -- plugins/; then
  echo "No change under plugins/. No version bump needed."
  exit 0
fi

base_manifest="$(git show "$base_ref:$manifest_path" 2>/dev/null || echo '{}')"
head_manifest="$(cat "$manifest_path")"

BASE_MANIFEST="$base_manifest" HEAD_MANIFEST="$head_manifest" node -e '
const semverPattern = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?(?:\+[0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*)?$/;

const parse = (version) => {
  const match = semverPattern.exec(version ?? "");
  if (!match) return null;
  const [, major, minor, patch, prerelease] = match;
  return { core: [major, minor, patch].map(Number), prerelease: prerelease ? prerelease.split(".") : [] };
};

const compareIdentifiers = (a, b) => {
  const aIsNumber = /^\d+$/.test(a);
  const bIsNumber = /^\d+$/.test(b);
  if (aIsNumber && bIsNumber) return Number(a) - Number(b);
  if (aIsNumber !== bIsNumber) return aIsNumber ? -1 : 1;
  return a < b ? -1 : a > b ? 1 : 0;
};

const compare = (a, b) => {
  for (let i = 0; i < 3; i++) if (a.core[i] !== b.core[i]) return a.core[i] - b.core[i];
  if (!a.prerelease.length || !b.prerelease.length) return b.prerelease.length - a.prerelease.length;
  for (let i = 0; i < Math.min(a.prerelease.length, b.prerelease.length); i++) {
    const order = compareIdentifiers(a.prerelease[i], b.prerelease[i]);
    if (order) return order;
  }
  return a.prerelease.length - b.prerelease.length;
};

const baseVersion = JSON.parse(process.env.BASE_MANIFEST).version ?? "0.0.0";
const headVersion = JSON.parse(process.env.HEAD_MANIFEST).version;
const fail = (reason) => {
  console.error(`::error file=plugins/flow-state/.claude-plugin/plugin.json::${reason}`);
  console.error("This PR changes plugins/. Bump \"version\" in plugins/flow-state/.claude-plugin/plugin.json.");
  console.error("Users only get an update when the version string changes. See CONTRIBUTING.md for patch, minor or major.");
  process.exit(1);
};

const head = parse(headVersion);
if (!head) fail(`version "${headVersion}" is not valid semver (MAJOR.MINOR.PATCH).`);
const base = parse(baseVersion);
if (!base) fail(`base version "${baseVersion}" is not valid semver.`);
if (compare(head, base) <= 0) fail(`version ${headVersion} must be greater than the base version ${baseVersion}.`);
console.log(`Version bump OK: ${baseVersion} -> ${headVersion}.`);
'
