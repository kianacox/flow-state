# Guardrails

Two layers. The Claude Code hook stops an agent before the command runs. The GitHub ruleset stops everyone on the server.

## Git guardrails hook

Copy this skill's `scripts/block-dangerous-git.sh` to `.claude/hooks/block-dangerous-git.sh`, and mark it executable (`git update-index --chmod=+x`). It blocks:

| Command | Blocked when |
|---|---|
| `git push --force`, `-f`, `--force-with-lease`, `+<ref>` | The target is the default branch |
| `git push --force --all`, `git push --mirror` | Always: they reach the default branch |
| `git push --delete <b>`, `-d <b>`, `:<b>` | `<b>` is the default branch |
| `git branch -d`, `-D`, `--delete` | The branch is the default branch |
| `git reset --hard` | Always |
| `git clean -f`, `--force`, any flag cluster with `f` | Always |

It allows `--force-with-lease` and `--force` to every other branch: `flow-state:fixing-merge-conflicts` force-pushes rebased stacks with a lease.

It finds the default branch with `git symbolic-ref refs/remotes/origin/HEAD`, and falls back to `main`. It makes no network call. When `origin/HEAD` is not set in a clone, set it once with `git remote set-head origin --auto`.

It splits the command on `&&`, `||`, `;`, `|` and `&`, and checks each part. It reads the command with `jq` when present, and with a bash pattern match when not.

On a block it exits 2 and writes the reason to stderr. Claude Code shows the reason to the agent.

Add the hook to `.claude/settings.json`. Merge into existing `hooks`; keep every other setting:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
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

It pipes hook JSON for 24 blocked and 16 allowed commands and prints one line per case. **Done when** it prints `all cases passed`. When the user changed the blocked list in the interview, add a case for each change to the report.

## Branch protection

Offer the ruleset in interview topic 9. Show the JSON. Apply it only after the user says yes to it. Without admin rights the call fails with 403 or 404; report that, and give the user the file to apply.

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

1. Check for an existing ruleset first: `gh api repos/<repo>/rulesets --jq '.[] | [.id, .name, .enforcement] | @tsv'`. Read each one with `gh api repos/<repo>/rulesets/<id>`. When one already targets the default branch, show the difference and update it with `gh api -X PUT repos/<repo>/rulesets/<id> --input <scratch>/ruleset.json` instead of adding a second.
2. Else create it: `gh api repos/<repo>/rulesets --input <scratch>/ruleset.json`.
3. Confirm: `gh api repos/<repo>/rules/branches/<default branch> --jq '.[].type'` lists `deletion`, `non_fast_forward`, `pull_request` and `required_status_checks`.

Apply it only when the default branch already has the first commit pushed: the PR rule blocks a direct push. On the existing path, apply it after the CI check has run once on the setup PR, so the check name is real (`gh api repos/<repo>/commits/<sha>/check-runs --jq '.check_runs[].name'`).

Classic branch protection may also exist (`gh api repos/<repo>/branches/<default branch>/protection`; 404 means none). Leave it in place, and report it.

## Workflow token

Offer it in interview topic 9. Apply it only after the user says yes to it. Set the default `GITHUB_TOKEN` permission to read:

```sh
gh api -X PUT repos/<repo>/actions/permissions/workflow -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
```

Confirm with `gh api repos/<repo>/actions/permissions/workflow --jq .default_workflow_permissions`. A workflow that needs more asks for it in its own `permissions:` block.
