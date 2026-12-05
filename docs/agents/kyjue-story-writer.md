# kyjue-story-writer

Writes one work item at a time for Kyjue: Story, Task, Sub-task, Bug, Change Request, or Job. It does not write Epics. Use [kyjue-epic-writer](kyjue-epic-writer.md) for those.

- **Definition:** `~/.claude/agents/kyjue-story-writer.md` (owner's Mac only)
- **Output:** `~/Documents/kyjue-agent-tickets/<type>/<YYYY-MM-DD>-<kebab-case-summary>.md`. The type folder is `story`, `task`, `sub-task`, `bug`, `change request`, or `job`. Use the lowercase form with hyphens.
- **Reference:** `docs/ticket-types.md`, and the good examples in `docs/agents/fixtures/good-*.md`

## Choosing the type

| Ask for | You get | Estimate field |
|---|---|---|
| A user-visible capability in one sprint | Story | `story_points` |
| Non-story work such as a refactor, a setup step, or a test | Task | `hours_estimate` |
| A small step of a Story or Task | Sub-task (needs `parent`) | `hours_estimate` |
| Something that behaves differently from what is expected | Bug (needs `severity`) | None |
| A planned change to live behavior or stored data | Change Request | None |
| Recurring work with a schedule | Job | None |

If the request is large or spans several weeks, the agent says it is an Epic and stops.

## How to use it

Give the agent the behavior you want, the role it serves, and the platform. For a Bug, give the steps you took and what you saw:

```
Use kyjue-story-writer. Story: a User assigns a work item to a sprint from
the Backlog row menu. Platform macOS. Parent Epic is the sprint planning
Epic, if it exists.
```

```
Use kyjue-story-writer. Bug: the sprint name goes blank after rename. Steps:
open Backlog, choose Rename on a sprint, press Return. Severity: you decide,
with a reason. Platform macOS.
```

For a Bug the agent needs the real steps. It will not guess them. Missing steps become a note under Notes, not an invented repro.

## What correct output looks like

- The checker prints PASS.
- A Story has the sentence "As a <named role>, I want ..., so that ...", at least three numbered acceptance criteria, and `story_points`.
- A Bug has numbered steps, one sentence for the expected result, one for the actual result, and a `severity` of Critical, High, Medium, or Low with a reason.
- A Change Request has a rollback plan with at least two concrete steps and a planned date in `YYYY-MM-DD`. The approver is an open question, because the approval step is still a project decision.
- A Job has a concrete schedule and a runbook with at least two numbered steps.
- No estimate on a Bug, Change Request, or Job. No `story_points` on anything but a Story.

## How to check it

```
python3 scripts/check_ticket.py ~/Documents/kyjue-agent-tickets/story/<file>.md
```

A PASS means the file follows the rules. It does not mean the Story is the right Story. Read the acceptance criteria and ask whether a developer could tell from them when the work is done.

## Known limits

- The app cannot import these files yet.
- The checker does not check whether a parent key exists. It only checks that a Sub-task has one.
- The agent is told to search existing tickets for a duplicate before it writes. It can only search the output folder, not the app's work items.
- Owner fields stay as `[username]` until real usernames exist.

## How to make it better

Follow the loop in [README](README.md#how-to-make-an-agent-better). Common fixes:

- **Acceptance criteria are vague.** Add a Story example with three criteria that name a screen and a result, and point to the "Given/When/Then" template.
- **Bugs invent steps.** Strengthen the rule to say that missing steps go under Notes, and ask the agent to list what it still needs.
- **Severity is inconsistent.** Keep the severity definitions in the Bug template as they are. Add one example per severity if the agent keeps mixing them up.
- **A new type is needed.** Add its template and required headings to the agent, then add a `REQUIRED_HEADINGS` entry in `check_ticket.py` and a good and bad fixture.

## Change history

- 2026-12-05: Created. Covers six types. Runs the checker before replying.
