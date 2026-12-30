---
name: grilling
description: Grill the user relentlessly about a plan, decision, or idea until you reach a shared understanding, including the test seams. Use when the user wants to stress-test their thinking, plan a feature before a spec, or uses any 'grill' trigger phrases.
---

Interview the user relentlessly until you reach a shared understanding. Map this as a **design tree**: every decision branches into the decisions that hang off it.

## Rounds

Work the tree in **rounds**. The **frontier** is every decision whose prerequisites are already settled: the questions you can ask _now_ without guessing at answers you haven't heard yet. Ask the whole frontier in one round: number each question and give your recommended answer. Then end the turn and wait for the user's answers before the next round.

Format a round like so:

```
❓ **Q1** - **<question title>**: <question body, might be multiple paragraphs, including multiple choices>

➡️ <your recommended answer>

---

❓ **Q2** - **<question title>**: <question body, might be multiple paragraphs, including multiple choices>

➡️ <your recommended answer>
```

Word each question so "yes" accepts your recommended answer.

Each round the user answers reshapes the tree: settled decisions push the frontier outward and unblock questions that depended on them. Recompute the frontier and ask the next round. A question whose answer depends on another question still open in this round belongs to a _later_ round, not this one.

## Facts and decisions

Finding _facts_ is your job, never the user's. When a frontier question needs a fact from the environment (code, files, tools, docs), dispatch a subagent to find it. Make the first line of its brief:

`Read ${CLAUDE_PLUGIN_ROOT}/WORKER.md before anything else.`

Don't ask the user for anything you could look up yourself. Don't block on the subagent: a running lookup is an unsettled prerequisite, so only the questions downstream of it wait for its report. Ask the rest of the frontier now.

The _decisions_ are the user's: put each to them and wait.

## Test seams

The **test seams** are a branch of every design tree. A seam is the place where tests drive the feature and observe its result. Put the seams to the user as frontier questions once the behaviour they test is settled. Recommend seams by these rules:

- Prefer an existing seam to a new one.
- Use the highest seam that can observe the behaviour.
- Use as few seams as possible. The ideal number is one.
- A seam that drives a form uses values that the form's validation accepts. Name one concrete input for each error path the user sees.

The full rules are under "Test seams" in `${CLAUDE_PLUGIN_ROOT}/skills/to-spec/SKILL.md`.

## Done

The frontier is empty when every branch of the design tree is visited, every fact is looked up, the test seams are agreed, and nothing is silently assumed.

Then post a short summary of the shared understanding. End it with a `## Test seams` section: one line per agreed seam, with what it drives and what it observes. Ask the user to confirm the summary, and end the turn.

Do not act on the plan until the user confirms. After confirmation, offer `flow-state:to-spec` as the next step.

When another skill runs this interview with a fixed topic list, skip the test-seams rules and the `## Test seams` section, and do not offer `flow-state:to-spec`. After the user confirms the summary, hand control back to the calling skill.
