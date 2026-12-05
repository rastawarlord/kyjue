---
type: Story
summary: Assign a work item to a sprint from the Backlog
status: To Do
priority: High
owner: [username]
parent: EPIC-KJU-12
sprint: [to be planned]
story_points: 3
platform: macOS
labels: [backlog, sprints]
---
## Story
As a User, I want to assign a work item to a sprint from the Backlog, so that I can plan the sprint without opening each item.

## Context
The Backlog groups items by sprint. Today a User must open an item and change its sprint in the detail view. This story adds a Sprint choice to the Backlog row menu.

## Acceptance criteria
1. Given a work item in the Backlog with no sprint, when the User chooses Assign to sprint, then the list shows every open sprint and the current sprint is marked.
2. Given the User picks a sprint, when the change is saved, then the item moves into that sprint's group and the activity history records the change.
3. Given a closed sprint, when the User opens the list, then the closed sprint is not offered.

## Out of scope
- Moving several items at once.
- Changing a sprint's dates.

## Notes
1. Should the choice include the program increment as well as the sprint? Owner: product owner.
