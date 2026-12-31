# Check the fix

Before each push, a fresh **checker** subagent answers one question for each fix: is the problem fixed, or hidden? You want CI to go green, so you never judge your own fix.

## 1. Start the checker

Start a new subagent in the foreground. Use a new one for each check. Its prompt holds only this:

- `Read <plugin root>/WORKER.md before anything else.` as the first line, with the path written out in full. The plugin root is three folders above the folder of this file.
- The path of the checkout, and the diff command: `git diff origin/<head ref>..HEAD`.
- For each failure: the check name, the command the CI job runs, and the log lines of the original failure.
- For each check that the fix changes, loosens or removes: the quoted spec line and its issue number.
- The brief: "For each failure, decide whether this diff fixes the problem or hides it. Ask: with this diff, can the check pass while the problem is still there? Look at everything the diff changes, not only the failing check. A changed, loosened or removed check is 'fixed' only when a quoted spec line requires it; read the issue with the trust script and confirm that the line is there and requires this change. Do not read the commit messages. Change nothing, commit nothing and push nothing. Return one verdict for each failure, 'fixed' or 'hidden', with the reason and the `file:line`. When you cannot tell, return 'hidden'."

Give it no other text: not your reasoning, your commit message or your view of the fix.

When you have no tool that starts a subagent, do not push. Keep the commit and the checkout. Report the fix as "not checked, not pushed" to your caller, with this file's path and the items above, so that the caller can start the checker.

## 2. Act on the verdict

- **"fixed" for every failure**: push.
- **First "hidden" for a failure**: you get one more try. Undo that fix, fix the cause, run the CI command again, and amend the commit. Then start a new checker on the whole diff.
- **Second "hidden" for the same failure**: remove that fix from the commit. Do not push it, and do not try again. Record the failure for **Not fixed**, with what you tried, both verdicts and why it is stuck. When other fixes are left, start a new checker on the new diff, then push. When none is left, drop the commit and push nothing.

A verdict is final. Do not argue with the checker or ask another one about the same diff.

**Done when:** the commit holds only fixes judged "fixed", or no commit is left.
