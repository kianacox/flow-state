# Slicing rules

A **slice** is one tracer bullet: a thin vertical cut through the feature that goes to production by itself. Each slice becomes one pull request.

## The shippable test

Check each slice against every line. A slice is ready only when all lines are true.

- [ ] It merges to the default branch and nothing breaks.
- [ ] Production stays safe with only this slice in it. Users see either nothing new or a finished thing.
- [ ] Its own tests prove it works.
- [ ] It works without any slice that comes after it. It can use slices that come before it.
- [ ] A reviewer can tell why it exists. Its PR says what uses it next.

When a slice fails a line, fix it in one of these ways, then run the test again:

- Merge it into the slice that comes next.
- Hide it behind a keystone or a flag (see [Slice shapes](#slice-shapes)).

## Slice shapes

Find the row that matches the slice, and do what the row says.

| The slice is... | Do this |
|---|---|
| A complete change that users see | Ship it alone. |
| Plumbing that users never see (types, components, a data layer) | Ship it alone only when it only adds code and has tests. Name the slice that calls it next. When a reviewer cannot judge it without its caller, merge it into the first slice that calls it. |
| In production, but not ready for users | Use a **keystone**: build all the parts first, and add the entry point (link, menu item, route) in the last slice. Use a **flag** instead when users can already reach the route, or when behaviour changes. |
| A replacement for old code | Use a **parallel change** in three slices: add the new code, move the callers to it, then delete the old code. |
| A refactor that the feature needs first | Make it a **prefactor**: its own slice, first in the order, with no behaviour change and tests that guard the old behaviour. |
| Mechanical (rename, codemod, format, file move) | Give it its own slice with "mechanical" in the title. The reviewer checks the script or command, not each line. |

Keep structure changes and behaviour changes in different slices. When one slice must hold both, put them in different commits.

## Expand–contract

Some mechanical changes have a large **blast radius**: one edit (rename a column, change the type of a shared symbol) breaks call sites all over the codebase. No vertical slice can stay green through that edit. Order it as **expand–contract**:

1. **Expand**: add the new form next to the old form. Nothing breaks.
2. **Migrate**: move the call sites to the new form in batches. Size each batch by blast radius, for example one package or one directory. Each batch is its own slice. CI stays green between batches, because the old form is still there.
3. **Contract**: delete the old form when no caller uses it. This slice depends on every migrate batch.

## Size signals

These signals tell you to look at the plan again. They are not limits.

- Review is easy at about 100 to 400 lines written by hand. Review quality falls at about 1,000 lines.
- The number of files counts too. 200 lines in one file is easy to review. 200 lines across 50 files is hard.
- More than three slices in one dependency chain makes a deep stack of PRs. A deep stack brings rebase churn, CI failures far from their cause, and approvals that go out of date.
- Leave out lockfiles, generated code, snapshots, assets and mechanical changes when you count.
- A slice over a signal is acceptable. When it cannot split, say why in its issue.

## When the slices are not clear

Make the whole change on a scratch branch. Write down each thing that breaks, in the order it breaks. Delete the branch. The first things that broke are the first slices.
