---
type: Epic
summary: Show sprint health on the Timeline for every program increment
status: To Do
priority: High
owner: [product owner username, to be assigned]
target_start: 2027-01-11
target_end: 2027-03-22
program_increment: PI-2027-1
labels: [timeline, sprints, reporting]
---
## Background
Teams plan a program increment across up to six two-week sprints, but the Timeline shows only item bars. A project lead cannot see at a glance which sprint is at risk, which items have rolled over, or how much of the program increment is still empty. During the last two program increments, three sprints closed with unfinished work that had not been flagged until the sprint review. Rolled-over work was moved to the Backlog by hand each time.

## Goal and success measures
Every program increment shows sprint health on the Timeline, so a project lead can see risk before a sprint closes.
- Rolled-over items are visible on the Timeline. Baseline: 0 visible. Target: 100 percent of rolled-over items marked.
- Sprint health is shown for every sprint in the program increment. Baseline: not shown. Target: shown for all six sprint slots.
- Time to find an at-risk sprint drops from about 10 minutes to under 1 minute. Baseline: 10 minutes. Target: under 1 minute in a usability check with five users.

## Scope
### In scope
- A health band above each sprint on the Timeline, showing done, in progress, blocked, and rolled-over counts.
- A marker on each item that has rolled over from a previous sprint.
- Empty program-increment time shown as its own band, so planners see unused capacity.

### Out of scope
- Changing how rollover works. Rollover rules stay as agreed.
- Notifications or email alerts about sprint health.
- Editing sprint health directly. It is calculated from work items.

## Who is affected
- **User:** sees the health band and rollover markers. Can click a sprint band to filter the Timeline to that sprint.
- **Administrator:** sees the same view. Can export the Timeline data through the existing administrator exports, with spreadsheet protection applied.
- **AI Agent:** can read sprint health through the same view. Cannot change sprint dates or rollover settings, because those are project-management decisions and need a person.

## Approach
1. Calculate sprint health from work-item status and sprint membership. Do this first, with no visual change, and check the counts against the Backlog.
2. Add the health band above each sprint on the Timeline, reusing the existing sprint shading.
3. Add the rollover marker. Use the existing rollover record so the marker agrees with what the Backlog shows.
4. Add the empty-capacity band for unused program-increment time.
5. Check the three success measures with five users before calling the Epic Done.

Step 1 has no visual change, so it is the first thing to review. Steps 2 to 4 depend on step 1.

## Child items (planned)
| Short name | Type | Platform | Depends on | Notes |
|---|---|---|---|---|
| Health calculation | Story | Shared | None | Counts by status and sprint. Story points, not hours. |
| Health band on Timeline | Story | macOS | Health calculation | Reuses sprint shading. |
| Rollover marker | Story | macOS | Health calculation | Must match the Backlog. |
| Empty-capacity band | Task | macOS | Health band | Hours estimate. |
| Sprint filter on click | Sub-task | macOS | Health band | Hours estimate. |
| Health counts test | Task | Shared | Health calculation | Covers the counts against the Backlog. |

## Risks and mitigations
| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Health counts disagree with the Backlog | Medium | High | Build the calculation first with no visuals, and check it against the Backlog before any UI work. |
| Timeline becomes too busy to read | High | Medium | Limit to four counts per sprint. Test with five users in step 5. |
| Rollover marker drifts from the stored rollover record | Low | High | Read the stored rollover record. Do not recalculate it. |

## Security and privacy considerations
The health view reads work items that a user is already allowed to see. It adds no new data and no new export. Any export that includes the health counts uses the same spreadsheet protection as the existing CSV export, so a formula in an item title cannot run. The view does not write to the database.

## Dependencies
- Sprint and rollover rules in the agreed project rules. No new decision needed.
- The Timeline layout work already on the Timeline. No other Epic is required first.

## Open questions
1. Should a sprint with no items show a health band at all? Owner: product owner.
2. Is "blocked" counted as at risk, or only items that have rolled over? Owner: product owner.
3. Who is the accountable owner for this Epic? Owner: project lead, to assign.

## Acceptance for the Epic
- A user can open the Timeline and see a health band above each sprint with done, in progress, blocked, and rolled-over counts.
- Each rolled-over item shows a marker, and the marker matches the Backlog.
- Unused program-increment time shows as an empty-capacity band.
- Clicking a sprint band filters the Timeline to that sprint.
- The three success measures are checked with five users, and the results are recorded in the Epic.
