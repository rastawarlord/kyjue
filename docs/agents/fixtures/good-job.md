---
type: Job
summary: Export the weekly sprint summary to a spreadsheet file
status: To Do
priority: Low
owner: [username]
platform: macOS
labels: [reporting, export]
---
## Schedule or trigger
Every Monday at 09:00 local time.

## Owner
[username]

## Inputs
The sprint store and the list of sprints closed in the last seven days.

## Outputs
One spreadsheet file per week in the reports folder, with spreadsheet protection applied to every text cell.

## Runbook
1. Open the Administrator window.
2. Choose Export and select Sprint summary.
3. Confirm the file name has the current week's date.
4. Open the file and check that the row count matches the closed sprints.
