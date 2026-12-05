# kyjue-epic-writer

Writes complete Epic tickets for Kyjue. An Epic is a large goal that spans sprints or program increments and groups child tickets. Use it to draft Epics and to test the app's Epic capability.

- **Definition:** `~/.claude/agents/kyjue-epic-writer.md` (owner's Mac only)
- **Output:** `~/Documents/kyjue-agent-tickets/epics/<YYYY-MM-DD>-<kebab-case-summary>.md`
- **Reference:** `docs/ticket-types.md`, and the good example in `docs/agents/fixtures/good-epic.md`

## When to use it

Use it when the goal is weeks or months of work, has several separate parts, and needs one accountable owner. If the work fits in one sprint with one deliverable, use [kyjue-story-writer](kyjue-story-writer.md) instead. The writer says so when a request is too small for an Epic.

## How to use it

In Claude Code, open `~/Documents/kyjue` and ask for the Epic. Give the outcome, the people it serves, and the dates if you know them:

```
Use kyjue-epic-writer to write an Epic. Outcome: a project lead can see
sprint health on the Timeline before a sprint closes. Serves: project leads
and Users. Target window: 2027-01-11 to 2027-03-22. Owner: leave as a
placeholder.
```

What you give it changes the result:

- A **measurable outcome** gives it real success measures. Without one it writes a placeholder and lists the gap under open questions.
- **Dates** fill `target_start` and `target_end`. It checks that the end is not before the start.
- An **owner username** fills `owner`. Without one it writes `[username]`, which is correct until you have one.
- **Known child tickets** appear in the children table. Otherwise it plans them.

The writer replies with the file path, the summary, the owner, the dates, and the number of open questions. It does not paste the whole Epic back.

## What correct output looks like

- The checker prints PASS. The agent runs it before replying.
- Front matter has `type: Epic`, a 6-to-12-word `summary` with no final period, `status: To Do`, a `priority`, and an `owner`.
- No `story_points`, `hours_estimate`, `estimate`, or `progress` anywhere. Epics have no estimate and no progress value.
- The Description has all 13 headings in order, from Background to Acceptance for the Epic.
- The children table has at least three rows, each with a type. The risks table has at least three rows.
- Open questions are numbered and each names an owner.

## How to check it

```
python3 scripts/check_ticket.py ~/Documents/kyjue-agent-tickets/epics/<file>.md
```

Then read the file as a product owner would. The checker cannot judge whether the goal is worth doing, whether the success measures are real, or whether the children are right. Those are judgments for a person.

## Known limits

- The app cannot import these files yet. They are for review and for testing.
- GitLab's Free tier has no Epics. If you want one in GitLab, the agent can write it as an issue with an `epic` label, but only after you confirm.
- Owners stay as placeholders until real usernames exist.

## How to make it better

Follow the loop in [README](README.md#how-to-make-an-agent-better). Common fixes for this agent:

- **Epics come out too thin.** Raise the word target in the "Writing rules" section, and add a second good example with a different kind of goal.
- **It invents a sprint or a number.** Repeat the "do not invent a decision" rule near the top of the file, and give the placeholder form for each field.
- **The risks are generic.** Add a rule that every risk must name the Kyjue screen, data, or rule it affects.
- **The checker is too strict on a real case.** Change the rule in `check_ticket.py` only after you decide the rule is wrong, and add a `good-*` fixture that shows the case.

## Change history

- 2026-12-05: Created. Runs the checker before replying.
