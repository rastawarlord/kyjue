# Ticket types: shared Core and Software matrix

Scope: the types shared by Core and Software work. "Service Management and Custom Types" come later.

| Type | Main fields | Notes |
|---|---|---|
| Epic | Goal, description (up to 10,000 characters), target start, target end, owner, child items, progress roll-up | No estimate. Progress comes from child tickets. |
| Story | "As a… I want… so that…" statement, acceptance criteria (required, editable, up to 10,000 characters), story points, parent epic, sprint | Acceptance criteria must be filled in before Done. Story points only. |
| Task | Description (up to 10,000 characters), due date, assignee, hours estimate | General-purpose ticket. Hours estimate. |
| Sub-task | Parent (Story or Task only), short description, assignee, hours estimate | Hours estimate. |
| Bug | Steps to reproduce, expected result, actual result, environment, severity (color-coded), affected version, attachments | Severity is separate from priority. No estimate. |
| Change Request (Core) | Reason, impact, risk, rollback plan, approver, planned date | Approver sign-off step is pending a decision (see Open questions). |
| Job (Core) | Schedule or trigger, owner, inputs and outputs, runbook link | Recurring work. No estimate. |

## Decisions

1. **Shared types:** the seven types above are shared by Core and Software and use this one matrix.
2. **Estimates (agile practice):** story points on Story only. Hours on Task and Sub-task. Epic, Bug, Change Request, and Job have no estimate.
3. **Bug severity:** color-coded: Critical (red), High (orange), Medium (yellow), Low (green).
4. **Editable text limit:** acceptance criteria and description fields are editable and accept up to 10,000 characters.
5. **Workflow:** the same for every type for now: To Do, Blocked, In Progress, Review, Done. Steps must be addable and removable per project as projects mature.
6. **AI agents:** can do everything except Administrator tasks (for example, deleting a user or changing a password). Agents can edit tickets and assign tickets to other agents or project members.

## Open questions

- Change Request approver step: it conflicts with decision 5 (same workflow for all types). Options: see the pros and cons in the chat.
