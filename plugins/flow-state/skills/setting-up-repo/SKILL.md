---
name: setting-up-repo
description: Set up a repo so agents and flow-state can work in it safely - git hooks, Conventional Commits, CI, coding standards, AGENTS.md/CLAUDE.md, cloud-session setup, git guardrails and branch protection. Use when the user wants to start a new repo, make an existing repo ready for agents or flow-state, add pre-commit hooks or commit linting, write coding standards or an AGENTS.md/CLAUDE.md, or protect the default branch.
---

# Setting up a repo

Make the repo **flow-state ready**: every item of [`references/checklist.md`](references/checklist.md) is `ok`. The checklist is the single list of outputs. The new path builds it; the existing path audits against it.

Rules for every step:

- Use the GitHub REST API through `gh api` only. Do not use `gh pr`, `gh issue`, `gh repo` or GraphQL: cloud sessions reject them.
- Get the **repo** from `git remote get-url origin`: the last two path segments, without `.git` (`acme/web`). Get the **default branch** with `gh api repos/<repo> --jq .default_branch`.
- The bundled scripts are in `${CLAUDE_SKILL_DIR}/scripts/`. The references call this folder `<skill dir>`.
- Put mechanical rules in the formatter, linter and hooks. Prose holds judgement calls only.
- To wait for the user, end the turn and say what reply you need.

## 1. Pick the path

Look at the working directory:

- **New**: no git repo, no commits, or no project files. Project files are a manifest, lockfile or toolchain file ([`references/detection.md`](references/detection.md)). A README, a licence and a `.gitignore` alone do not count.
- **Existing**: anything else.

On the existing path, also find the ecosystem, the package manager, the current commands for the four checks, the hook tool, and whether it is a **monorepo**. Use [`references/detection.md`](references/detection.md).

This skill holds the process, not tool picks. The repo's files show what it uses. For anything missing, you propose and the user decides in the interview.

**Done when:** you have told the user which path you take, and why, in one line.

## 2. Audit (existing path only)

Run every probe in [`references/checklist.md`](references/checklist.md). Show the gap table `# | Item | State | Proposed fix` for all items, then the report-only lines. End the turn. Ask the user to approve the fixes, or to strike some.

**Done when:** the user has replied. The approved rows are the **gaps**. With no gaps, skip to step 7.

## 3. Interview

Run `flow-state:grilling` with the Skill tool. Give it these topics as the design tree. Tell it that this tree has no test-seams branch, and that after the user confirms the summary, control returns to this skill, not `flow-state:to-spec`.

| # | Topic | Opened by checklist gap |
|---|---|---|
| 1 | Stack and package manager; the install command; how a cloud session installs the toolchain ([`references/hooks.md`](references/hooks.md#cloud-setup)) | 3–6, 9, 11, or when not clear from the files |
| 2 | Formatter and linter, and how strict the rules are | 3, 4 |
| 3 | Test runner and test style | 6 |
| 4 | Typecheck strictness | 5 |
| 5 | Commit convention: Conventional Commits, allowed types and scopes | 8 |
| 6 | Hook stages (default: pre-commit = format + lint staged files; commit-msg = Conventional Commits; pre-push = typecheck + tests). New repos: how lefthook is installed, and the command that activates it ([`references/hooks.md`](references/hooks.md#hook-tool)) | 7, 11 |
| 7 | Coding-standards judgement calls: naming, errors, module boundaries, comments | 2 |
| 8 | What agents must never do in this repo | 1 |
| 9 | Guardrails, branch protection and the workflow token. Show the ruleset JSON from [`references/guardrails.md`](references/guardrails.md#branch-protection) and the token setting from [`references/guardrails.md`](references/guardrails.md#workflow-token) | 12–14 |

- **New path:** all topics.
- **Existing path:** only the topics the gaps open.

Recommended answers for topics 1–4:

- Recommend the tools the repo already uses first.
- For a missing tool, propose the ecosystem's current common choice, with one line on why. Offer one or two other choices. When you are not sure what is current, say so.
- The user decides. Do not pick a tool for the user.

Do not ask about a glossary or ADRs. `flow-state:domain-modeling` creates them later.

**Done when:** the user has confirmed the grilling summary. The ruleset and the workflow token setting are each approved only when the user said yes to it in topic 9.

## 4. Build

### New path

1. `git init -b main` when there is no repo. Use another branch name only when the user asked for it.
2. Build the minimal project from the interview answers: the manifest, the config for each agreed tool, the four check commands at the root, one small module and one passing test. Add tools with the package manager, pinned to the latest stable version, so the lockfile exists. Do not copy version numbers from memory. Add a `.gitignore` for the build output and the tool caches.
3. Install lefthook as agreed in topic 6. Write the lefthook config, the commit-msg check and CI from [`references/hooks.md`](references/hooks.md).
4. Write `AGENTS.md`, `CLAUDE.md` and `docs/CODING_STANDARDS.md` from [`references/guidance.md`](references/guidance.md).
5. Write the cloud setup ([`references/hooks.md`](references/hooks.md#cloud-setup)) and the git guardrails hook ([`references/guardrails.md`](references/guardrails.md)) into one `.claude/settings.json`.

### Existing path

1. Start from the fresh default branch: `git fetch origin <default branch>`, then `git switch -c chore/agent-setup origin/<default branch>`.
2. When `CONTEXT.md` exists, rename it to `GLOSSARY.md` with `git mv` ([`references/guidance.md`](references/guidance.md#legacy-contextmd)).
3. Fix each gap with the references its checklist row names. Keep the repo's tools and layout. Commit each concern on its own, with a Conventional message (`chore: add git hooks`, `ci: run the checks on every PR`, `docs: add coding standards`).

**Done when:** every approved gap has a change, and every file in the checklist exists.

## 5. Verify

Run each check and fix what fails before you go on:

1. The four checks from the repo root (format-check, lint, typecheck, test). Each passes.
2. Prove the hooks, as in [`references/hooks.md`](references/hooks.md#prove-the-hooks). On the new path, the first commit is the proof: `chore: set up the repo`. A bad message fails the commit-msg hook.
3. The CI workflow runs the same commands as the hooks. Compare them line by line.
4. `bash -n` passes on every script under `.claude/hooks/` and on `scripts/check-commit-msg.sh` when present.
5. `.claude/settings.json` parses as JSON (`jq . .claude/settings.json`, or another JSON parser on the machine).
6. The guardrails test passes: `bash ${CLAUDE_SKILL_DIR}/scripts/test-guardrails.sh .claude/hooks/block-dangerous-git.sh`.
7. The cloud setup runs, as in [`references/hooks.md`](references/hooks.md#cloud-setup).
8. `git ls-files` lists the lockfile, when the package manager writes one.

**Done when:** every check above passed, and you hold the output of each.

## 6. Publish

### New path

When `git remote get-url origin` already gives a GitHub repo, skip steps 1 and 2, and push to it in step 3 with no `git remote add`.

1. Propose the owner (the signed-in user from `gh api user --jq .login`, or an org), the name (the folder name) and the visibility (private). End the turn and wait for the user to confirm.
2. Create the repo. Do not use `gh repo create`. Set `private` to `false` only when the user chose public.
   - For the user: `gh api user/repos -f name=<name> -F private=true --jq .clone_url`
   - For an org: `gh api orgs/<org>/repos -f name=<name> -F private=true --jq .clone_url`
3. `git remote add origin <clone url>`, `git push -u origin <branch from build step 1>`, then `git remote set-head origin --auto` so the guardrails hook finds the default branch. The push runs the pre-push hook.
4. Apply each setting the user approved in topic 9, and nothing else: the workflow token, then the ruleset ([`references/guardrails.md`](references/guardrails.md)). The first push must come before the ruleset.

### Existing path

1. Open the PR with `flow-state:pr`, on its **Open it** path.
2. Wait for the CI check to report on the PR head. Poll `gh api repos/<repo>/commits/<sha>/check-runs --jq '.check_runs[] | [.name, .status] | @tsv'` in a short sleep loop. Use the CI job's name in the ruleset.
3. Apply each setting the user approved, and nothing else: the workflow token, then the ruleset ([`references/guardrails.md`](references/guardrails.md)).

**Done when:** the repo or PR URL is printed, and each approved GitHub setting is confirmed by its read-back call.

## 7. Report

- The path taken, and the repo or PR URL.
- The checklist, one line per item with its state now. For any item still not `ok`, say why.
- The output summary of each verify check.
- **GitHub issues**: enabled or not (`gh api repos/<repo> --jq .has_issues`). `flow-state:to-spec` and `flow-state:to-slices` need them; offer to turn them on when they are off.
- **Auto-fix**: it needs the [Claude GitHub App](https://github.com/apps/claude) on the repo. Remind the user to install it.
- Next step: `/flow-state:grilling <idea>`.
