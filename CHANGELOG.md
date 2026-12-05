# Changelog

All notable changes to Kyjue are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The project has no released version yet.

## [Unreleased]

### Added
- Work item types for Epic, Story, Task, Sub-task, Bug, Change Request, and Job
- Assignee picker that chooses from accounts, including AI agent accounts
- About section in Settings → General, with the app version and a statement that the app makes no network connections
- Ticket checker (`scripts/check_ticket.py`) that enforces the ticket rules for every type
- AI agent guides and a human and agent workflow in `docs/agents/`

### Changed
- Long text fields accept up to 15,000 words, with a 200,000-character cap
- Targets and schemes are named `kyjue-<platform>` (for example `kyjue-Mac`)
- Window toolbar and sidebar match the page background

### Security
- Administrator actions (rename, delete, backup, restore, export) check the signed-in role inside the service
- Spreadsheet exports neutralize cells that begin with formula characters
