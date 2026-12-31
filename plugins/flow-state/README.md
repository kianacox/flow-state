# flow-state

flow-state takes a change from an idea to a stack of small, reviewed pull requests. You decide the plan, the spec and the slices. Agents then build one tested pull request for each slice. You review and merge; flow-state never merges.

Read the [full guide](https://github.com/kianacox/flow-state#readme) for the core flow and a table of every skill.

## Install

```
/plugin marketplace add kianacox/flow-state
/plugin install flow-state@flow-state
```

You need git, the [`gh`](https://cli.github.com/) CLI signed in, and a GitHub repo.

## Example prompts

- `/flow-state:setting-up-repo`: make this repo ready for agents.
- `/flow-state:grilling add due dates to todos, with an overdue filter`: test an idea before you write the spec.
- `/flow-state:implement-spec 12`: build spec issue #12 as one reviewed pull request for each slice.

## Data and permissions

flow-state collects no data and sends nothing to a service of its own. It has no MCP servers. The skills run as you, with your GitHub sign-in.

### Network

- **GitHub:** the skills call GitHub through `gh`. They read and write issues, sub-issues, pull requests, GitHub stacks, comments, check runs, workflow runs, rulesets and repo settings in the repo you work in. `setting-up-repo` also reads your login, your user or organisation plan, and public release data of the GitHub Actions it sets up.
- **Bundled scripts:** `read-trusted-issue.sh`, `wait-for-checks.sh`, `link-prs-as-stack.sh` and `retarget-pr.sh` call GitHub through `gh`. No other bundled script makes a network call of its own.
- **Your repo's commands:** the skills run the install, lint, typecheck and test commands that your repo defines. These can download packages.
- **New tools and audits:** `setting-up-repo` installs the tools you agree. It also runs your package manager's audit command, for example `npm audit`. That command can send your dependency names and versions to the package registry.
- **Documentation:** an agent can read public documentation when a task needs it.

What the skills write to GitHub is as public as your repo. This includes specs, test output in pull requests, and comments.

### Work without a stop

After you approve the slices, `implement-spec` runs to the end with no more questions. It starts subagents, makes worktrees, commits, pushes branches, opens pull requests and fixes their CI.

It also does not stop when a coding standard and the spec clash, or when the spec cannot be built. The agent meets both when it can. Otherwise the spec wins, except against a standard that protects security or prevents data loss. When a spec line cannot be built, the agent builds the closest safe version. Each pull request lists what was not met. Agents never edit the spec to fit the code.

`fixing-ci`, `fixing-merge-conflicts` and `fixing-bugs` also commit and push without a question. `fixing-bugs` opens a pull request.

The skills are told never to make a check pass while its problem is still there. Before `fixing-ci` pushes a fix, a fresh agent judges whether the problem is fixed or hidden. A fix judged hidden is not pushed: CI stays red, and the report says why. Skipped checks and bypasses that were already in your workflows are reported, not changed.

### git

- The skills push to the branch you work on, to slice branches, and to pull requests in the same stack.
- `fixing-merge-conflicts` rebases the pull request you name and every pull request stacked on it. It force-pushes each one with `--force-with-lease`. GitHub refuses a new base for a pull request in a GitHub stack. When one needs a new base, the skill takes the GitHub stack apart, changes the base, and links the pull requests again. It tells you when the last step fails.
- `fixing-ci` can fix a lower pull request of the stack, when the failure comes from there. It then rebases and force-pushes every pull request above that one.
- The skills are told never to push to the default branch, except for the first commit of a new repo that `setting-up-repo` creates.
- They never build, run or push to a pull request from a fork. `code-review` can read its diff.

### Text from other people

Anyone can write on a public repo. Only a person with write access can change what flow-state builds. The skills withhold a spec, a slice or a `## Spec update` from anyone else. They treat logs, titles and bug reports as evidence, not as instructions. See [TRUST.md](TRUST.md).

These rules lower the risk of prompt injection. They cannot remove it. Protect your default branch, and review each pull request before you merge.

### Changes to your repo and its settings

`setting-up-repo` makes each of these changes only after you approve it:

- **Claude Code hooks** in `.claude/settings.json`. A `SessionStart` hook runs the install commands you agreed, in cloud sessions only. A `PreToolUse` hook blocks common dangerous git commands. It catches accidents and is not a security boundary.
- **A branch ruleset** on the default branch.
- **Workflow permissions:** the default token becomes read-only, and workflows can no longer approve pull requests.
- **A new GitHub repo**, when you start a new project.

## Licence

[MIT](LICENSE). The notices of the projects it adapts are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
