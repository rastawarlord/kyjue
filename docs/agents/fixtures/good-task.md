---
type: Task
summary: Add a backup check to the nightly maintenance script
status: To Do
priority: Medium
owner: [username]
hours_estimate: 4
platform: Shared
labels: [backup, maintenance]
---
## Description
Add a check to the maintenance script that confirms the newest backup file is less than 24 hours old and exits with an error if it is not. The check reads the backup folder only and changes nothing.

## Done when
- The script exits 0 when the newest backup is less than 24 hours old.
- The script exits 1 and prints the age of the newest backup when it is older.

## Notes
1. Which folder holds the backups in the release build? Owner: developer.
