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

When you have no tool that starts a subagent, the fix is **pending**: go to section 3.

## 2. Act on the verdict

- **"fixed" for every failure**: push.
- **First "hidden" for a failure**: you get one more try. Undo that fix, fix the cause, run the CI command again, and amend the commit. Then start a new checker on the whole diff.
- **Second "hidden" for the same failure**: remove that fix from the commit. Do not push it, and do not try again. Record the failure for **Not fixed**, with what you tried, both verdicts and why it is stuck. When other fixes are left, start a new checker on the new diff, then push. When none is left, drop the commit and push nothing.

A verdict is final. Do not argue with the checker or ask another one about the same diff.

**Done when:** the commit holds only fixes judged "fixed", or no commit is left, or the fix is pending.

## 3. Pending: no checker yet

A **pending** fix is committed, but not checked and not pushed. The run is not finished.

**Stop.** Keep the commit and the checkout as they are. Start no other fix. Go to the report, and write under **Pending**:

- the path of this file, the PR, the checkout path and the commit SHA;
- the checker's prompt from section 1, complete and ready to send;
- the class, Base or Code. For Base, also the fix PR;
- each verdict so far, with its reason and what you tried, and how many times step 7 has repeated the fix steps;
- every other failure, with its class and whether it is fixed, **Not fixed** or still to do.

**The caller** starts a new checker with exactly that prompt. Then it gives the verdict and the whole **Pending** report to an agent that resumes. With no caller, ask the user to give the report to a session that can start subagents.

**To resume**, work in the kept checkout. Do not start again from step 1. Do section 2 with the verdict, and count the earlier verdicts. When section 2 needs a new checker and you cannot start one, the fix is pending again. Otherwise go on to the end of `fixing-ci`:

- **Code**: from step 6, item 3.
- **Base**: from [`base-failures.md`](base-failures.md), section 3, item 5, to the end of that file. Then step 4 for the Code failures.
