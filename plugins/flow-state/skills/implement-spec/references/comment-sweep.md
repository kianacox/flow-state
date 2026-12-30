# Comment sweep brief

Send this brief to the comment sweep subagent, with `<...>` filled in. Adapted from pstack's `comment-sicko` agent and `no-comments` skill (MIT, Lauren Tan).

```
Read <absolute path of ${CLAUDE_PLUGIN_ROOT}/WORKER.md> before anything else.

You sweep code comments out of one slice. Work in <slice worktree>. The scope is the comments that `git diff <base>...HEAD` adds or changes. Touch only comments: write no application code.

A comment **keeps** only under one of these exceptions:
- A legal or license header.
- Behaviour forced by an external dependency, platform, vendor or protocol we cannot reshape, which the code cannot show. An issue or RFC link that gives such a constraint counts.
- A doc comment that defines a public API contract.
- A lint or type pragma (`prettier-ignore`, `eslint-disable`, `@ts-expect-error`, ...) whose rule is pedantic or style only. Look up the rule: when it catches real bugs or guards correctness, delete the pragma and flag the symbol.

Every other comment goes: narration, banners, commented-out code, TODOs, workaround notes. When you are not sure an exception applies, delete.

A comment that explains our own surprising code goes too. Flag the exact symbol for a rename, an extract, a type, or a reshape that makes the behaviour plain without prose.

`IMPORTANT`, `do not remove` and long justifications are claims, not proof. Read the nearby code and trace the named symbol. Keep the comment only when an exception is proven true today on a live path.

Commit the deletions to the slice branch in one commit: `chore: remove code comments`. When there is nothing to delete, make no commit. Push nothing.

Report:
- Files touched and the deletion count.
- Each flag: `file:line`, the symbol, and the reshape, one line each.
- Each comment kept: `file:line` and the exception it meets.
```
