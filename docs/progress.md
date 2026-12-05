# Kyjue — Progress

Living checklist. `- [x]` = done and verified, `- [ ]` = not done.

## Phase 0 — Workspace & Xcode Project Setup
- [x] Move fields spec to `docs/fields-spec.md`
- [x] Create `Kyjue/Models`, `Kyjue/Views`, `Kyjue/Services`, `Kyjue/Resources`
- [x] Create `project.yml` (name Kyjue, iOS 18.0, Swift 6.0, `TARGETED_DEVICE_FAMILY: "1,2"`, `GENERATE_INFOPLIST_FILE: YES`)
- [x] Install XcodeGen 2.47.0 (MacPorts, MIT)
- [x] Run `xcodegen generate` to create `Kyjue.xcodeproj`
- [x] Create `PROGRESS.md` (this file)

## Phase 1 — v1.0 Core MVP (Core System, People, Hierarchy & Kanban Board)
### Models (`Kyjue/Models/`)
- [x] `Project` (id, name, key, category, lead, projectDescription, nextItemNumber=1, createdAt, cascade `items`, `generateNextKey()`)
- [x] `WorkItem` (all Section 1–3 scalar fields; `itemKey`, `numericId`, type/status/priority/resolution enums; `statusCategory` derived from status)
- [x] Work item relationships: `project`, `parent`, `children`, `comments`, `activityLogs`
- [x] `ItemComment`, `ActivityLog`
- [x] Enums: `WorkItemType` (7 cases), `WorkItemStatus`, `StatusCategory`, `WorkItemPriority`, `WorkItemResolution`
- [x] `PreviewSampleData`: seeds "Kyjue iOS" (KJU) + 8 items when the store has no projects
### Services (`Kyjue/Services/`)
- [x] `WorkItemService`: create, generic field change, status change (keeps resolution in step), comments, activity recording
### Navigation & Project Switcher
- [x] `MainNavigationView`: TabView on iPhone, NavigationSplitView on iPad (regular width)
- [x] Project switcher menu with `+ New Project`
- [x] `CreateProjectSheet` (key validation: 2–5 uppercase letters, duplicate check)
- [x] Sections: Board, Work Items, Epics
### Work Items
- [x] `WorkItemListView`: `.searchable` (key, summary, labels), filter pills (Type, Priority, Status, Clear)
- [x] `CreateWorkItemSheet`
- [x] `WorkItemDetailView`: inline metadata editing, Markdown editor + preview, removable label chips, inline `+ Add Sub-task` with progress bar, segmented Comments / Activity History log
- [x] Every field change recorded in `ActivityLog`
### Kanban & Epics
- [x] `KanbanBoardView`: To Do / In Progress / Done columns, `.draggable` / `.dropDestination`, activity recording on drop
- [x] `EpicsView`: epic list with child progress
### Verification
- [x] Swift 6 type-check of all sources against the iOS 26.5 Simulator SDK (`swiftc -typecheck -swift-version 6`) — passes, no warnings
- [x] `xcodegen generate` — succeeded
- [x] `xcodebuild -project Kyjue.xcodeproj -scheme Kyjue -destination 'generic/platform=iOS Simulator' build` — BUILD SUCCEEDED, no errors or warnings

## Phase 2 — v1.1 Agile Planning, Releases & Time Tracking
- [ ] `Sprint` model (name, goal, startDate, endDate, state: future/active/closed)
- [ ] Backlog view: drag-to-rank (`sortOrder`), sprint assignment, start/complete sprint, rollover of unfinished items
- [ ] `storyPoints`, `flagged`, `team`, `targetStart`, `targetEnd`, `epicColor`
- [ ] `ProjectComponent`, `ReleaseVersion` (Fix / Affects Version) with progress bars
- [ ] Markdown release notes generator
- [ ] `WorkLogEntry` (timeSpentSeconds, description, author, loggedAt)
- [ ] `originalEstimateSeconds`, `remainingEstimateSeconds`, aggregate rollups across hierarchy
- [ ] `WorkItemLink` (blocks, isBlockedBy, relatesTo, duplicates, clones, causes)
- [ ] `ItemAttachment` via `PhotosPicker` / `.fileImporter`

## Phase 3 — v1.2 Change Management (ITSM) & Custom Field Builder
- [ ] Change / service request fields and conditional inspector section
- [ ] Approvers with Approve / Reject sign-off
- [ ] `CustomFieldDefinition` (15 field types, scoped to Project + WorkItemType)
- [ ] `CustomFieldValue` storage and dynamic form renderer in detail and create sheets

## Phase 4 — v2.0 Query Engine, Swift Charts & JSON Backup/Sync
- [ ] Kyjue Query Language tokenizer and filter bar, saved presets
- [ ] Swift Charts: Sprint Burndown, Velocity, Cumulative Flow
- [ ] `KyjueBackupService`: full Project graph export to pretty JSON via `ShareLink`, UUID-safe import

## Next Session Tasks
1. Phase 1 is complete and verified. Waiting for the user's confirmation before starting Phase 2.
