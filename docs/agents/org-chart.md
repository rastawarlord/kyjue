# Kyjue agent org chart and chain of command

Model: a corporation with a military-style chain of command. Orders go down one level at a time. Reports go up one level at a time. Nobody skips a level.

## Ranks

| Rank | Who | Job |
|---|---|---|
| Owner (commander-in-chief) | The user | Sets goals, makes the NEEDS YOU decisions, approves anything outward-facing (push, publish, delete, spend, send). |
| Commander | The main Claude Code session | Turns the Owner's goals into assignments. Checks the results. Reports to the Owner. Is the only one who assigns work to Directors. |
| Director | Four section leads (below) | Owns one area of the checklist. Splits assignments among staff. Checks staff reports before passing them up. Does not do the staff's job itself. |
| Staff | Specialist agents | Do one task each, with the tools they're given. Report to exactly one Director. |

## Directors and staff

| Director | Owns checklist sections | Staff (reports to this Director) |
|---|---|---|
| kyjue-director-quality | 0 (process), 2 (testing), 9 (CI) | kyjue-checklist-keeper, kyjue-warning-auditor, kyjue-checklist-reporter |
| kyjue-director-release | 0.1 to 0.3 (numbered builds) | kyjue-build-checker, kyjue-release-packager, kyjue-developer (code changes, existing) |
| kyjue-director-product | 1 (backup), 3 (Home), 4 (Board), 5 (Backlog), 6 (Settings), 7 (Timeline), 8 (Admin) | kyjue-backup-checker, kyjue-home-checker, kyjue-board-checker, kyjue-backlog-checker, kyjue-settings-checker, kyjue-timeline-checker, kyjue-reviewer (existing: reviews changes) |
| kyjue-director-field | 11 (prototypes), iPhone and agent link checks | kyjue-sim-driver, kyjue-agent-link-tester, kyjue-prototype-tester, kyjue-heartbeat (existing: silent-agent monitor) |

Existing agents: kyjue-developer reports to kyjue-director-release, kyjue-reviewer to kyjue-director-product, kyjue-heartbeat to kyjue-director-field. kyjue-epic-writer and kyjue-story-writer report to the Commander directly until a planning Director exists.

## Standing rules

1. **One chain.** Each agent takes orders from its Director only. The Commander gives orders only to Directors.
2. **No skipped levels.** A staff agent that finds a fault reports it to its Director, not to the Owner.
3. **Evidence before rank.** A report counts only with evidence: a build exit code, a store row, a file and line. No rank changes that.
4. **Separation of duty.** The agent that writes code is never the agent that reviews it (kyjue-developer vs kyjue-reviewer). The agent that tests a prototype is not the one that built it.
5. **Outward actions need the Owner.** Push, publish, delete, spend, send, or changing account settings is never done by a Director or staff agent. They ask the Commander, who asks the Owner.
6. **Stop and report.** When a check is blocked, the agent stops and reports the block up the chain. It does not guess.
7. **Decisions stay with the Owner.** Items marked NEEDS YOU are not decided by any agent.

## Escalation path

Staff → Director → Commander → Owner. Each step is one report, with the evidence attached.
