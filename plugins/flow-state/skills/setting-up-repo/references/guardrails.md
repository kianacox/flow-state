# Guardrails

Two layers. The Claude Code hook catches common dangerous commands before an agent runs them by accident. The GitHub ruleset stops everyone on the server.

**The hook is not a security boundary.** It reads the text of a command, so it cannot see through a git alias, a shell variable, `xargs`, a script file or a direct `gh api` call. The ruleset is the real limit. Tell the user this in interview topic 9, and more so when the plan has no rulesets.

## Git guardrails hook

Copy this skill's `scripts/block-dangerous-git.sh` to `.claude/hooks/block-dangerous-git.sh`. Run `git add .claude/hooks/block-dangerous-git.sh`, and after it `git update-index --chmod=+x .claude/hooks/block-dangerous-git.sh`: `update-index` changes only a file that is already in the index. It blocks:

| Command | Blocked when |
|---|---|
| `git push --force`, `-f`, `--force-with-lease`, `+<ref>` | The target is the default branch, or the command does not name its branch (none, `HEAD` or `@`) |
| `git push --force --all`, `git push --mirror` | Always: they reach the default branch |
| `git push --delete <b>`, `-d <b>`, `:<b>` | `<b>` is the default branch |
| `git branch -d`, `-D`, `--delete` | The branch is the default branch |
| `git reset --hard` | Always |
| `git clean -f`, `--force`, any flag cluster with `f` | Always |

It allows `--force-with-lease` and `--force` to every other branch that the command names: `flow-state:fixing-merge-conflicts` force-pushes rebased stacks with a lease.

It finds the default branch with `git symbolic-ref refs/remotes/origin/HEAD`, and falls back to both `main` and `master`. It makes no network call. When the repo has an `origin`, run `git remote set-head origin --auto` before you test the hook, on the new path and on the existing path.

It splits the command on `&&`, `||`, `;`, `|` and `&`, and checks each part. It reads the command with `jq` when present, and with a bash pattern match when not. When it cannot read the command, it blocks. It can also block text that only mentions a dangerous command, for example `echo "git reset --hard"`. In a force push, write the branch name and the lease SHA out in full: a `$(... HEAD)` in the command reads as an unnamed branch.

On a block it exits 2 and writes the reason to stderr. Claude Code shows the reason to the agent.

Add the hook to `.claude/settings.json`. Merge into existing `hooks`; keep every other setting:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash|PowerShell",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/block-dangerous-git.sh"
          }
        ]
      }
    ]
  }
}
```

### Test it

Run this skill's test against the repo's copy, from the repo root:

```sh
bash <skill dir>/scripts/test-guardrails.sh .claude/hooks/block-dangerous-git.sh
```

It pipes hook JSON for blocked and allowed commands, and prints one line per case. **Done when** it prints `all cases passed`. When the user changed the blocked list in the interview, add a case for each change to the report.

## Branch protection

Offer the ruleset in interview topic 9. Show the JSON. Apply it only after the user says yes to it.

### Plan limits

GitHub's [rulesets availability](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets): "Rulesets are available in public repositories with GitHub Free and GitHub Free for organizations, and in public and private repositories with GitHub Pro, GitHub Team, and GitHub Enterprise Cloud." So a **private repo on a Free plan cannot use rulesets**.

Check before you ask topic 9:

1. Visibility: `gh api repos/<repo> --jq .private`. On the new path, the GitHub repo does not exist yet: treat it as private, the publish default, unless the user asked for public.
2. Plan, when the repo is private: for a user repo, `gh api user --jq .plan.name`; for an org repo, `gh api orgs/<org> --jq .plan.name`. An empty value means the token cannot see the plan: ask the user for it in topic 9.
3. When the repo is private and the plan is `free`, tell the user before topic 9: rulesets are not available on this plan. Offer a public repo or a paid plan. Mark checklist item 13 report-only.

When a ruleset call fails with 403 or 404, read the message. When it names the plan or an upgrade (for example "Upgrade to GitHub Pro or make this repository public"), report "not available on this plan", and mark item 13 report-only. This is not an error. Else the call failed for want of admin rights: report that, and give the user the file to apply.

Write `<scratch>/ruleset.json`. Put the CI job name in `context`: `ci` for the workflow this skill writes.

```json
{
  "name": "default branch",
  "target": "branch",
  "enforcement": "active",
  "bypass_actors": [],
  "conditions": {
    "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] }
  },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    {
      "type": "pull_request",
      "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false
      }
    },
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": false,
        "do_not_enforce_on_create": true,
        "required_status_checks": [{ "context": "ci" }]
      }
    }
  ]
}
```

1. Check for an existing ruleset first: `gh api repos/<repo>/rulesets --jq '.[] | [.id, .name, .enforcement] | @tsv'`. Read each one with `gh api repos/<repo>/rulesets/<id>`. When one already targets the default branch, update it instead of adding a second. Start `<scratch>/ruleset.json` from the existing ruleset, not from the template: keep its `name`, and keep each rule or setting that is stricter than the template (for example, more required approvals or more required checks). Add only the missing rules. Show the difference, then run `gh api -X PUT repos/<repo>/rulesets/<id> --input <scratch>/ruleset.json`.
2. Else create it: `gh api repos/<repo>/rulesets --input <scratch>/ruleset.json`.
3. Confirm: `gh api repos/<repo>/rules/branches/<default branch> --jq '.[].type'` lists `deletion`, `non_fast_forward`, `pull_request` and `required_status_checks`.

Apply it only when the default branch already has the first commit pushed: the PR rule blocks a direct push. On the existing path, apply it after the CI check has run once on the setup PR, so the check name is real (`gh api repos/<repo>/commits/<sha>/check-runs --jq '.check_runs[].name'`).

Classic branch protection may also exist (`gh api repos/<repo>/branches/<default branch>/protection`; 404 means none). Leave it in place, and report it.

## Workflow token

Offer it in interview topic 9 only when checklist item 14 is a gap. Apply it only when item 14 is a gap and the user said yes to it. Set the default `GITHUB_TOKEN` permission to read:

```sh
gh api -X PUT repos/<repo>/actions/permissions/workflow -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
```

Confirm with `gh api repos/<repo>/actions/permissions/workflow --jq .default_workflow_permissions`. A workflow that needs more asks for it in its own `permissions:` block.

## Head branch deletion

The repo setting "Automatically delete head branches" deletes a PR's branch after the PR is merged. GitHub then [points each open PR based on that branch](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/merging-a-pull-request) at the merged PR's base. This helps you merge a stack from the bottom up when it is not a GitHub stack. A branch protection rule or ruleset can stop the deletion, so check the base of the next PR before you merge it.

Read the setting and your rights:

```sh
gh api repos/<repo> --jq '{admin: .permissions.admin, delete_branch_on_merge}'
```

| Result | Checklist item 15 |
|---|---|
| `delete_branch_on_merge` is `true` | `ok` |
| `admin` is `true`, `delete_branch_on_merge` is `false` | `missing`. This is a gap: offer it |
| Anything else, or the call fails | `unknown`. Not a gap: do not offer it. Report the value GitHub gave, or "not visible", and the manual step below. Continue |

On the new path, the GitHub repo may not exist yet. Offer the setting in topic 9, and read it after the repo is created.

Offer it in interview topic 9. Tell the user that it applies to every PR in the repo, also those flow-state did not make. Apply it only when item 15 is a gap and the user said yes to it. After a no, or no answer, change nothing, and report the item as declined.

```sh
gh api -X PATCH repos/<repo> -F delete_branch_on_merge=true --jq .delete_branch_on_merge
```

Confirm with a new read: `gh api repos/<repo> --jq .delete_branch_on_merge` gives `true`.

When the change fails, the setting stays as it was. This does not stop the run: report the setting, the reason in the message and the manual step, and go on with the next step. A 403 or 404 from GitHub means that you have no admin rights. In a Claude Code cloud session, the proxy can refuse the change also for an admin ("Repository settings writes are not permitted through this proxy"). Do not look for a way round it.

**Manual step**, for a repo admin: Settings > General > Pull Requests > "Automatically delete head branches".
