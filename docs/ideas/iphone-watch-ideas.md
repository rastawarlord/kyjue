# Kyjue on iPhone and Apple Watch: feature ideas

Status: brainstorm for your review. Nothing here is built or approved yet.
Date: 2026-12-05.

## What Kyjue must solve (from the product vision)

- AI agent teams plan and track work: tasks, AI owners, due dates, sprints or a backlog.
- Work moves from To Do to Done on boards.
- Dependencies show how work connects and surface blockers.
- Reports show how a project is tracking.
- Views: lists, boards, timelines, calendars.

Most of the team is AI agents. So the phone and watch are mainly for a human to **see what the agents are doing, step in when needed, and hand out work**. They are not for typing long tickets on a small screen.

## The coordination problem to solve first

1. **Assign:** a human hands work to an agent or a person in a few taps or a voice note.
2. **Know the status:** which agent is working on what, and what is stuck.
3. **Get needed:** the agent asks for a decision, and the human answers from the phone.
4. **Know it is done:** a short alert, with the result one tap away.

Every idea below should serve one of these four steps.

## iPhone ideas

| # | Idea | Why it helps | Apple capability (free SDK) | Effort |
|---|---|---|---|---|
| 1 | **Agent board (At a glance):** who is working on what, with a "needs you" lane at the top | Answers the first question a manager has | SwiftUI lists, `ContentUnavailableView` | S |
| 2 | **Needs-you inbox:** blockers, questions from agents, and change requests waiting for approval | One place to unblock the team | Local notifications, `.badge` | M |
| 3 | **Voice assign:** say "Assign the login bug to the review agent, due Friday" | Fastest way to hand out work on the move | Speech framework (on-device), App Intents | M |
| 4 | **Quick capture share sheet:** send a link or text from Safari or Mail into a new work item | Captures work where it appears | Share Extension | M |
| 5 | **Home and Lock Screen widgets:** my open items, sprint burn-down count, blocker count | Status without opening the app | WidgetKit, `AppIntent` buttons | M |
| 6 | **Live Activity for the active sprint:** progress bar on the Lock Screen while a sprint is running | Team progress is visible all day | ActivityKit | M |
| 7 | **Swipe to advance:** swipe a row to move it to the next status or flag it blocked | Triage in seconds | `.swipeActions` | S |
| 8 | **Shortcuts and Siri:** "What's blocked?", "Mark KJU-12 done" | Hands-free status checks | App Intents, Siri Shortcuts | M |
| 9 | **Focus filter:** during Focus mode show only the current sprint | Limits distraction | `SetFocusFilterIntent` | S |
| 10 | **Activity feed with agent names:** the audit trail already exists (`ActivityLog`) | Trust in what agents changed | Existing model | S |
| 11 | **Offline queue:** edits made without signal sync later | Works on a plane or in a basement | Local store first, sync later | M |

## Apple Watch ideas

| # | Idea | Why it helps | Apple capability | Effort |
|---|---|---|---|---|
| 1 | **Blocked alert with haptic:** a tap on the wrist when an agent is blocked | Fastest signal that a human is needed | Local notifications, haptics (`WKInterfaceDevice`) | S |
| 2 | **Glance complication:** count of "needs you" items | Status with a glance | WidgetKit accessory complications | S |
| 3 | **Approve or answer:** approve a change request or answer a yes/no question from an agent | Unblocks work without the phone | Watch notification actions | M |
| 4 | **Focus timer on an item:** start and stop time on a work item, saved as a `WorkLogEntry` | Real effort data, no typing | Watch app timer, existing `WorkLogEntry` | M |
| 5 | **Dictated ticket:** dictate a title and pick a type and priority from chips | Capture an idea in seconds | watchOS dictation in `TextField` | S |
| 6 | **Sprint ring:** progress for the current sprint | Quick check | Activity rings style, SwiftUI `Gauge` | S |

## Ideas that tie the devices together

- **Handoff:** start a ticket on the Watch, finish it on the Mac (`NSUserActivity`).
- **Agent status line:** each agent posts a one-line status on its item ("Running tests, 2 failures"). The phone and watch show the latest line. Needs an agent write path: the existing agent access tokens can be used.
- **Escalation rules:** an item blocked for more than N hours notifies the owner. The rule is set per project.
- **Decision log:** every answer given from the phone or watch is saved with a timestamp in `ActivityLog`.

## Decisions I need from you

1. **iCloud / CloudKit sync:** your Xcode team is a **Personal Team** (free). Personal Teams cannot turn on iCloud or CloudKit. Sync needs the paid Apple Developer Program. Under the free-resources rule I will not buy or upgrade it. Options: (a) you decide to upgrade, (b) we keep local-only data for now and sync later, or (c) we sync through a free route, such as a shared file on your Mac. My pick: (b) until you decide.
2. **Which ideas to build first:** my pick is the iPhone "Needs-you inbox" (idea 2), the Watch "Blocked alert" (idea 1), and the agent board (idea 1). They cover the four coordination steps.
3. **Agent writes:** should agents post status through the existing agent access token, or should status come only from item changes?

## Suggested order

1. Agree the coordination steps and the first three ideas above.
2. Build the iPhone agent board and needs-you inbox on local data.
3. Add the Watch blocked alert and complication.
4. Add sync only after the CloudKit decision.

## New ideas (added 2026-12-05)

| # | Idea | Why it helps | Free Apple capability | Effort |
|---|---|---|---|---|
| N1 | **Agent heartbeat:** each agent shows when it last reported, and goes amber when silent past a set time | Shows a stuck agent before work is late | Local data, `Date` math, local notification | S |
| N2 | **Approval queue:** one-tap approve or reject for Change Requests that name an approver | Change Request approval is a planned decision; this gives it a dedicated screen | Existing approver field and approval step | S |
| N3 | **Backlog-to-sprint on phone:** move backlog items into the active sprint with a drag or a menu | Sprint planning without a Mac | Existing sprint services, drag and drop | M |
| N4 | **Ask an agent:** send a question or instruction to an agent from the item; replies appear as comments | Keeps the coordination in the ticket, not in side chats | Existing comments model; agent replies come through the access token path | M |
| N5 | **Morning digest:** one local notification each morning listing what agents finished and what is blocked | Catches up after a night of agent work | Local notifications, `UNCalendarNotificationTrigger` | S |
| N6 | **Undo last change:** shake or tap to undo the most recent move, using the activity log | Safe one-handed triage | Existing `ActivityLog` | S |
| N7 | **Bug report template:** a short form for Bug fields (steps, expected, actual, severity) with dictation | Good bug reports from a phone in seconds | Speech framework, existing Bug fields | M |
| N8 | **Dependency chain view:** tap a blocker to see the chain of items it holds up | Shows the real cost of a block | Existing `DependencyService` | M |
| N9 | **Done sound and haptic:** a short sound and tap when an agent finishes an item you follow | Ambient awareness without watching the screen | Local notifications, haptics | S |
| N10 | **Project focus widget:** a widget for one chosen project with its open count and top blocker | Quick status for a single team | WidgetKit with an `AppIntent` configuration | M |

## Discussion list (10 topics, one at a time)

Each topic gets its own conversation before we build it. Suggested order, by value and risk:

1. Needs-you inbox (iPhone, idea 2)
2. Blocked alert on Watch (Watch, idea 1)
3. Agent board (iPhone, idea 1)
4. Agent heartbeat (N1)
5. Approval queue (N2)
6. Ask an agent (N4)
7. Morning digest (N5)
8. Backlog-to-sprint on phone (N3)
9. Undo last change (N6)
10. Dependency chain view (N8)

## Free-only notes

- Local notifications, WidgetKit, App Intents, WatchConnectivity, and the Speech framework are free Apple SDK features.
- Remote push notifications from a server need the paid Apple Developer Program. They are out of scope unless you decide otherwise.
- CloudKit sync needs the paid program too. It stays off until you decide.
