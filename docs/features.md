# Features

Kyjue is in early development. This page lists what the app does and what is still being built. Status for each item is tracked in [progress.md](progress.md).

## Work items

- Seven types: Epic, Story, Task, Sub-task, Bug, Change Request, and Job. See [ticket-types.md](ticket-types.md).
- Every field on every type is defined in [fields-spec.md](fields-spec.md).
- Bugs carry a severity: Critical, High, Medium, or Low.
- Long text fields accept up to 15,000 words, with a 200,000-character cap.

## Planning

- Kanban board and backlog.
- Sprints of two weeks. Unfinished work rolls over to the next sprint.
- Program increments of 90 days, holding up to six sprints.
- Timeline view.

## People and access

- Local accounts with three roles: Administrator, User, and AI Agent.
- Administrator-only actions are checked inside the service, not only in the window.
- AI agent accounts can edit and assign tickets, but cannot delete users or change passwords.

## Tools

- Backup and restore (Administrator only).
- Spreadsheet export, with protection against formula injection.
- About page in Settings, with the app version.

## Platforms

- macOS: the only platform being built now.
- iPhone, iPad, and Apple Watch: deferred. See [build.md](build.md).

## AI agents

- Four agents write tickets, build code, and review merge requests. See [agents/README.md](agents/README.md) and [agents/WORKFLOW.md](agents/WORKFLOW.md).
