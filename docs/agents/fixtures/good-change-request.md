---
type: Change Request
summary: Move sprint rollover to run when the sprint closes
status: To Do
priority: High
owner: [username]
platform: Shared
labels: [sprints, rollover]
---
## Reason
Unfinished work currently moves to the next sprint only when someone opens the Backlog, so the next sprint can look wrong for hours.

## Impact
Every user who plans sprints. Rollover runs at sprint close instead of on the next view.

## Risk
Medium likelihood, High impact: a rollover that runs twice would duplicate items. Mitigation: rollover is idempotent, keyed on the item and sprint.

## Rollback plan
1. Turn off the sprint-close trigger in the sprint service.
2. Restore the on-view rollover call that was removed.
3. Run the rollover check against a copy of the store and confirm no duplicates.

## Planned date
2027-02-08

## Approver
[to be decided; the approval step is an open project decision]
