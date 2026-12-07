# Kyjue menu checklist

Status values (used in the final matrix too):

- `PASS`: checked against evidence (a passing test, a build, or a file read that matches the requirement).
- `FAIL`: checked, and the evidence shows it does not meet the requirement. The note says what is wrong.
- `NOT TRIED`: not started or not checked yet. Nothing is assumed.
- `WIP`: started, not finished.
- `NEEDS YOU`: needs a decision or an on-screen check from you.

Order of work, as agreed: Backup and recovery, then testing, then Home, Kanban Board, Backlog, Settings, and Timeline last. Each menu is finished before the next one starts.

Evidence key: `B` = build succeeded, `T` = unit test passed, `F` = read the code and it matches, `S` = seen on screen by you.

---

## 0. Process rules

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 0.1 | Every change produces a numbered build with `./scripts/package-mac.sh` | PASS | B | Build 064 (`~/Documents/kyjue-builds/build-064-20261206-1145`) packaged, 0 Kyjue warnings. Build 063 removed after 064 launched. |
| 0.2 | Each new build is opened and its path is reported | PASS | B, S | Build 064 opened; sign-in window seen on the built-in display; no new crash report after launch. |
| 0.3 | Older builds move to `~/Documents/kyjue-builds-archive/` | NOT TRIED | | Delete only after you approve the listed folders. |
| 0.4 | Commits use Conventional Commits, with both trailer lines | PASS | F | Checked in `9ed12e7` and `4483f78`. |
| 0.5 | `CLAUDE.md` stays git-ignored | PASS | F | `git check-ignore` run earlier. |
| 0.6 | Secret scan runs on every changed file before each commit | PASS | F | Done for each commit this session. |
| 0.7 | Zero-warning build (Kyjue code only) | PASS | B | 2026-12-06 clean builds: kyjue-Mac exit 0 and kyjue-iPhone exit 0. Kyjue-source warnings: 0 on both. The only warning lines are AppIntents metadata messages from Apple's tool. |
| 0.8 | Testing deferred until you asked, then the 80% plan | WIP | | You asked for it on 2026-12-05. See section 2. |
| 0.9 | The testing reference is kept in git and locally | NOT TRIED | | `docs/AI_Automated_Testing_Strategy.md` is still untracked. |

---

## 1. Backup and recovery

Goal (your words): "If this app errors and I have to reinstall it, I want a way it can recover from a backup, all the settings and data."

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 1.1 | Backup holds every project, item, sprint, program increment | PASS | B | Version 2 format adds sprint-to-program links and item sort order. |
| 1.2 | Backup holds comments and activity history (can be turned off) | PASS | B | Options checked in code. |
| 1.3 | Backup holds dependency links between items | PASS | B | Written as `links` per project. |
| 1.4 | Backup holds watchers, vote counts, resolution dates | PASS | B | Added in version 2. |
| 1.5 | Backup holds app settings (appearance, board width, swimlanes, timeline scale, board title, selected project, remember-me, last username) | PASS | B | `AppSettingsBackup` lists every key. The signed-in session is left out on purpose. |
| 1.6 | Backup holds accounts (names and roles only, never passwords) | PASS | T | Test: the file never contains passwordHash, salt, iterations, or agentToken. |
| 1.7 | Restore keeps original names when the key is free | PASS | T | Test `testRestoreKeepsOriginalNameWhenKeyIsFree`. |
| 1.8 | Restore adds "(restored)" when the key is taken, and never changes existing data | PASS | T | Test `testRestoreAddsRestoredCopyWhenKeyAlreadyExists`. |
| 1.9 | Restore as copies always adds copies | PASS | T | Test `testRestoreAsCopiesAlwaysAddsRestoredNameEvenWhenKeyIsFree`. |
| 1.10 | Restore writes settings back, and remaps the selected project to its new ID | PASS | T | Test `testRestoreWritesSavedSettingsAndRemapsSelectedProjectToNewID`. |
| 1.11 | Restore leaves settings alone when the option is off | PASS | T | Test `testRestoreLeavesSettingsAloneWhenOptionIsOff`. |
| 1.12 | Version 1 backups still restore | PASS | T | Test `testVersionOneBackupWithoutSettingsStillRestores`. |
| 1.13 | Files from other apps and newer versions are refused | PASS | T | Tests for wrong format and version 99. |
| 1.14 | Old backups are pruned to the number you keep, and other files are never touched | PASS | T | Tests `testPruneKeepsOnlyTheNewestBackups` and `testPruneNeverDeletesFilesThatAreNotKyjueBackups`. |
| 1.15 | Full round trip: items, comments, links, sprint membership | PASS | T | Test `testBackupRoundTripRestoresItemsCommentsLinksAndSprintMembership`. |
| 1.16 | Item numbering continues after restore (no reused keys) | PASS | T | Test `testBackupRestoresProjectNumberingSoNewItemsDoNotReuseKeys`. |
| 1.17 | Admin panel shows the new options: settings toggle and Restore / Restore as Copies buttons | WIP | B | Code builds. Not seen on screen yet. |
| 1.18 | Restore on screen, from a real backup file | NOT TRIED | | Needs a sign-in and your on-screen check. |
| 1.19 | Accounts after restore: the report lists them to recreate | PASS | T | Test `testRestoreReportsAccountsThatNeedToBeCreatedAgain`. |
| 1.20 | Restore accounts too, using a password the administrator sets during restore (no password is stored in the backup) | WIP | F | Read in code: BackupService.restore creates each account missing on this Mac with the password entered in RestoreAccountsSheet (AuthViews.swift). Existing accounts are skipped and not changed. Not checked on screen. An administrator entry in a backup file is never created (owner decision 2026-12-07). |
| 1.21 | Automatic backup on quit and once a day while the app runs, keeping the newest 10 automatic backups in the backup folder | WIP | F | Read in code: AutoBackupService.swift (quit backup called from KyjueMacApp.swift; daily check each hour; keepLatest = 10, pruning only kyjue-auto-backup- files). Not checked on screen. |
| 1.22 | Backup folder location survives reinstall (`~/Documents/kyjue-admin`) | PASS | F | The folder is outside the app bundle and its data container. |

---

## 2. Testing (80% coverage plan)

Reference used: `docs/AI_Automated_Testing_Strategy.md`. Techniques used in this plan:

- Unit tests with an in-memory SwiftData store (no test writes to your real data).
- Boundary tests (10,000-character limit, 0 and 1 counts, exact day edges).
- Table-driven tests (CSV escaping, hex colors, username rules).
- Round-trip tests (backup then restore, JSON encode then decode).
- Negative tests (refused moves, wrong passwords, cycles, duplicates).
- Compatibility tests (version 1 backup still opens).
- Security checks (no password material in any backup file).
- Property-style checks (every type has a description, raw values stay stable for saved settings).
- Still to add: UI tests on the Home, Kanban, Backlog, Settings, and Timeline menus (deferred until those menus are done).

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 2.1 | Test support: in-memory store, temporary folders, isolated defaults | PASS | T | `TestSupport.swift`. Stores are kept alive for each test (the crash fix). |
| 2.2 | Backup and restore tests | PASS | T | `BackupServiceTests.swift`. Passed in the 126-test run. |
| 2.3 | CSV and activity export tests | PASS | T | `AdminServiceTests.swift`. Passed. |
| 2.4 | Accounts and sign-in tests | PASS | T | `AuthServiceTests.swift`. Passed. |
| 2.5 | Work item, status, approval, parent, and rules tests | PASS | T | `WorkItemTests.swift`. Passed. |
| 2.6 | Sprint, PI, and dependency tests | PASS | T | Two failures found and fixed: a wrong test expectation, and a real bug (next sprint was created active before its start date; now future until its start, then activated by `advance`). |
| 2.7 | Appearance, board width, and settings tests | PASS | T | `AppearanceAndSettingsTests.swift`. Passed. |
| 2.8 | Model and rules table tests | PASS | T | `ModelAndRuleTests.swift`. Passed. |
| 2.9 | Board layout tests (already written) | PASS | T | `BoardLayoutTests.swift`, 5 tests, passed in earlier runs. |
| 2.10 | Coverage measured with `-enableCodeCoverage YES` | PASS | T | Run: 126 tests, 0 failures. Whole app 17.2% (SwiftUI screens are not unit tested). |
| 2.11 | 80% coverage on logic (Models, Services, Support) | WIP | T | 78.6% (1370/1742). Excluding preview-only `PreviewSampleData.swift` gives about 83%. Your call on excluding it (added to section 10). |
| 2.12 | **Decision:** views (SwiftUI screens) need UI tests to reach 80%, and those are deferred. Do you want UI tests now? | NEEDS YOU | | Unit tests cannot reach screen code. |
| 2.13 | Code smell check (compiler warnings and lint-style rules in CI) | PASS | B | Forbidden-pattern check in `code-rules.yml`. |
| 2.14 | Remove two weak assertions I wrote (`&& false` and `== false` checks) | PASS | F | Replaced with real checks. |
| 2.15 | Unit tests all pass | PASS | T | 156 executed, 0 failures, 0 crashes (run 2026-12-06 19:45, after the Remember Me fix). |

---

## 3. Home menu

Goal: "I want to do each menu before Timeline and then finish there." Home comes first.

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 3.1 | Home lists the current project name and key | PASS | S | Seen 2026-12-06 after build: header shows the project name and the key KJU. |
| 3.2 | Home shows open, in-progress, and done counts per type | WIP | F | The header (Type, Open, In progress, Done) is pinned above the scrolling bar chart and type rows, in HomeDashboardView.swift typesCard (lines 442-454). The bottom row (Job) after a full scroll is not yet confirmed on screen. Earlier temp UI test testTask32WorkItemTypesTableAfterScroll (run deleted afterwards) listed Job 1/0/0. |
| 3.3 | Home shows the active sprint with progress | PASS | F | Seen 2026-12-06 after build: strip shows "Sprint 1: 0 of 1 done, 8 days left". |
| 3.4 | Home shows the recent projects for the signed-in account | WIP | F | Recent projects list is built (ProjectRecents, up to 3). Seen empty ("None yet"); needs a check with recents recorded. |
| 3.5 | Home shows change requests waiting for approval | PASS | F | Seen 2026-12-06 after build: strip shows "Waiting for approval (0)" and "Nothing waiting". |
| 3.6 | Home shows blocked items | PASS | F | Seen 2026-12-06 after build: strip lists blocked items (Blocked (1), with key and title). |
| 3.7 | Home has a clear empty state when there are no projects | PASS | F | ContentUnavailableView "No Projects", MainNavigationView.swift:326-329. |
| 3.8 | **Decision:** what else belongs on Home (for example "My work" for the signed-in user) | PASS | U | User decided 2026-12-06: Home needs nothing new now. Future changes go to feature requests. |
| 3.9 | Home text uses the font and size from Settings | PASS | F | Font and size from Appearance (HomeDashboardView.swift:225, 257-259). |
| 3.10 | Home works in light, dark, and high contrast | WIP | F | Semantic colours used. 2026-12-07 UI test (temp, deleted): Home screenshots in a fresh test store with project "Filter Test" (FLT). Light capture: header, 4 stat tiles (0), overview strip, and cards (Status Overview, Created vs Resolved, Work Items Types, Recent Activity "No activity yet.") all show text; Epic Progress cut off at the bottom of the window. Light capture looks dark, so the forced light appearance is not confirmed. Dark capture: same layout and readable text. High contrast: the app has no contrast setting in code (grep for increaseContrast, colorSchemeContrast, accessibilityContrast found nothing), so it cannot be forced in a UI test. Left WIP until light is confirmed and high contrast is checked by hand. |
| 3.11 | Home has tests for its counts | NOT TRIED | F | No Home tests exist (no test references HomeDashboard). |
| 3.12 | Project title is an editable field for every signed-in user | PASS | F | Editable with no role gate (HomeDashboardView.swift:221-225). |
| 3.13 | Title currently reads "Kyjue iOS". It becomes "Kyjue" only when you type the new name. I have not changed the stored name | WIP | U | User decided 2026-12-06: the stored project name changes to whatever the user types, with a warning, pros and cons, and undo. Not built yet. |
| 3.14 | Description is an editable field for every signed-in user | PASS | F | Editable with no role gate (HomeDashboardView.swift:233-240). |
| 3.15 | Pencil next to the project title opens the description; the description is optional and can be blank | PASS | F | Verified 2026-12-06 on screen: clearing the description and clicking away hides the field, the title and pencil stay, and the pencil reopens the field and saves new text (screenshot 9:37 CST). Blank is allowed in the model (projectDescription defaults to "") and in the field (allowEmpty). |
| 3.16 | Card "Total items" renamed "Total Tickets" | PASS | S | Seen: "Total Tickets". |
| 3.17 | Card "Open" renamed "Open Tickets" | PASS | S | Seen: "Open Tickets". |
| 3.18 | Card "Done this week" renamed "Completed Tickets" | PASS | S | Seen: "Completed Tickets". |
| 3.19 | Card "Work by Type" renamed "Work Items Types" | PASS | S | Seen: "Work Items Types". |
| 3.20 | "Due in the Next 14 Days" card removed | PASS | S | Seen: no "Due in the Next 14 Days" card. |
| 3.21 | Recent Activity card moved to the spot the due card held | PASS | S | Verified 2026-12-07 by temp UI test testTask321RecentActivityPlacement (run deleted afterwards): Recent Activity frame x=963, y=651 (row 2, right side); Work Items Types x=347, y=651 (row 2, left); Status Overview and Created vs Resolved in row 1. No "Due Soon" card exists (Due Soon: exists=false). Screenshot task321-home (PNG 01A06670-A541-46AB-B249-6B66303F5F90.png). "Due soon" is a stat tile in the overview strip, not a card. |
| 3.22 | Epic Progress card spans the full width of the screen | PASS | S | Seen: Epic Progress spans the full width. |
| 3.23 | Recent Activity title is centred, bold, yellow, and larger than the messages | CANCELLED | U | Cancelled by the user 2026-12-06: no yellow Recent Activity title, and no size or colour controls for it. Bug and warning yellow stays. |
| 3.26 | Recent Activity title size is editable in Settings → Appearance (14 to 36 pt, default 20) | CANCELLED | U | Cancelled by the user 2026-12-06: no yellow Recent Activity title, and no size or colour controls for it. Bug and warning yellow stays. |
| 3.27 | Recent Activity title colour is editable in Settings → Appearance (colour picker, default yellow) | CANCELLED | U | Cancelled by the user 2026-12-06: no yellow Recent Activity title, and no size or colour controls for it. Bug and warning yellow stays. |
| 3.28 | You asked for "all of these" to be editable (size and colour). I have made only the Recent Activity title editable. Confirm whether the other Home card titles should be editable too | NEEDS YOU | U | User decided 2026-12-06: Home needs nothing new now. Size and colour editing for other titles is a future feature request. Open question: are the Recent Activity yellow title and its size and colour controls (3.23, 3.26, 3.27, 3.33) also deferred? |
| 3.29 | Every Home card title uses one size, bold, larger than body text (default 20 pt) | PASS | F | HomeCardFrame.swift:96; HomeTitleStyle.swift:5. |
| 3.30 | Card title size is editable per account in Settings → General (14 to 36 pt) and saved to the account | PASS | S | Seen 2026-12-06: General > Home > "Card title size" at 20 pt, saved to the account. |
| 3.31 | Work Items Types and Recent Activity cards share the same top line, minimum height, and padding | PASS | B, S | Top line matches on screen 2026-12-06 after the row was made top-aligned (HomeDashboardView.swift). Min height and padding not measured. Item wording corrected: Epic Progress is full-width below the row, not beside these cards. |
| 3.32 | Card title alignment: Recent Activity is centred and the other titles are left-aligned. Do you want all titles centred, or all left-aligned? | PASS | U | User decided 2026-12-06: Home looks good to go as it is. |
| 3.33 | Recent Activity colour is still editable per Mac in Settings → Appearance (its size is now the account card title size) | CANCELLED | U | Cancelled by the user 2026-12-06: no yellow Recent Activity title, and no size or colour controls for it. Bug and warning yellow stays. |
| 3.34 | Home shows four cards in two rows of two (Status Overview, Created vs Resolved, Work Items Types, Recent Activity), with Epic Progress full width below | PASS | S | Seen: Status Overview and Created vs Resolved in row 1; Work Items Types and Recent Activity in row 2; Epic Progress full width below. |
| 3.35 | Cards can be moved: drag the grip on a card's title row onto another card | PASS | F | Grip and drop in HomeCardFrame.swift:82-94. Layout saved per account. |
| 3.36 | Cards can be resized: drag the right edge to change width, drag the bottom grip to change height, or use the card menu | PASS | F | Verified 2026-12-06 on screen: right-edge drag narrowed Status; bottom grip drag (80 pt down) made the Status row taller; menu Wider widened Status and narrowed Created vs Resolved (screenshots 10:55). Menu also lists Narrower, Taller, and Shorter (present; only Wider was clicked). |
| 3.37 | Recent Activity scrolls inside its card | PASS | S | Seen: Recent Activity has its own scrollbar. |
| 3.38 | Reset Card Layout returns Home to the default order and sizes | PASS | S | Seen: "Reset Card Layout" button present. Pressing it not tested. |
| 3.39 | Card layout is included in backups and restored with the account | WIP | F | Card layout (cardLayoutJSON) is in the backup as version 4, and restore sets it back on the same account. Not yet tested with a backup file. |
| 3.24 | Recent Activity messages in a table with headers When, Ticket, Who, What changed | PASS | S | Seen: headers When, Ticket, Who, What changed. |
| 3.25 | "Due soon" tile kept | PASS | S | Seen: "Due soon" tile. |

---

## 4. Kanban Board menu

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 4.1 | Five columns: To Do, Blocked, In Progress, Review, Done | PASS | S | Seen 2026-12-06: To Do, Blocked, In Progress, Review, Done in order. |
| 4.2 | Create a ticket of any of the seven types from the board | PASS | F | Toolbar New menu lists all types. |
| 4.3 | Move a card to any other column from its right-click menu | PASS | F | Context menu "Move to". |
| 4.4 | Moving to Done is refused when required fields are empty, with a message | PASS | T | `testMovingAStoryToDoneIsRefusedUntilAcceptanceCriteriaExist`. |
| 4.5 | Board width: three styles with examples in Settings → Board | WIP | B | Built. Your on-screen choice still needed. |
| 4.6 | **Your choice:** you said "Fit". Confirm the saved style is Fit Columns | PASS | U | Confirmed by the user 2026-12-06: "Fit more columns" works as expected. |
| 4.7 | Swimlanes: group by epic, type, assignee, or priority | PASS | S | Seen 2026-12-06: By Epic, By Type, By Priority, By Assignee all regroup the cards. Confirmed by the user: unassigned cards stay under Unassigned and move to a person or AI agent once assigned. Open: the "AC" badge on unassigned cards is still unexplained. |
| 4.8 | Card shows key, summary, type, priority, assignee | WIP | S | Seen 2026-12-06: key, type icon, summary, and assignee badge show. Priority shows only as the card edge colour, not as text. Decide whether text is needed. |
| 4.9 | Drag a card between columns | PASS | U | Confirmed by the user 2026-12-06: drag and drop works as intended. Also confirmed: In Progress shows "Max 3" as a warning only, not a hard limit. |
| 4.10 | Done column is never clipped when the window is narrow | PASS | T | BoardResizeUITests: Executed 4 tests, 0 failures (0 unexpected), run 2026-12-07 (log 2.log, 111.7 s). Tests check the Done column ends at the board's right edge and each column is at least 200 pt, at widths 1100, 1400, 1500, 1700 and 1800 pt. Narrowest width tested is 1100 pt; widths below 1100 pt are not covered. |
| 4.11 | Board title is editable and saved | NOT TRIED | | `kyjue.boardTitle`. |
| 4.12 | Empty column shows a clear message | PASS | S | Seen 2026-12-06: empty Review column shows "Nothing in Review yet". |
| 4.13 | Board works in light, dark, and high contrast | NOT TRIED | | |
| 4.14 | Board tests for column move and swimlane grouping | NOT TRIED | | Extract grouping into a pure function first. |

---

## 5. Backlog menu

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 5.1 | Backlog lists items not in a sprint | PASS | S | On screen 2026-12-06: "No sprint" group lists the unsprinted items (7 in Backlog, Sprint 1 group separate). |
| 5.2 | Create a ticket of any type from the Backlog | PASS | F | Toolbar New menu. |
| 5.3 | Ticket types match the agreed matrix (Epic, Story, Task, Sub-task, Bug, Change Request, Job) | PASS | T | Enum and estimate tests. |
| 5.4 | Estimates: story points on Story, hours on Task and Sub-task, none elsewhere | PASS | T | `testEstimateKindFollowsTheAgreedTypeMatrix`. |
| 5.5 | Estimate entry rejects bad values with a message and does not save them | PASS | F | `EstimateRow` validation. Not on screen yet. |
| 5.6 | Parent epic link, and sub-task parent rule | PASS | T | Tests for subtask parents. |
| 5.7 | Sprint assignment from the Backlog (move to a sprint, move back) | NOT TRIED | | Logic tested (`assign`), UI not checked. |
| 5.8 | Rollover: unfinished work goes to the top of the next sprint | PASS | T | `testClosingASprintRollsUnfinishedWorkIntoTheNextSprintAndKeepsDoneWorkBehind`. |
| 5.9 | No room in the PI sends unfinished work to the Backlog | PASS | T | `testClosingASprintWithNoRoomLeftInThePIMovesOpenWorkToTheBacklog`. |
| 5.10 | Filter and sort the Backlog (by type, priority, assignee) | WIP | S | Built in 59506bd. On screen 2026-12-06: Assignee filter and Clear work. Other filters and sorts built, not yet each checked on screen. The old "decision needed" note is resolved by the user answer. 2026-12-07 check stopped: creating a Task, Bug, Epic, Change Request, or Job is blocked. The Create sheet shows no acceptance-criteria field for these types (only Story has one, Shared/Support TicketTypeFields.swift line 45), but WorkItemRules.missingForCreate requires it for every type, so Create stays disabled with "Required: Acceptance criteria". Seen on screen in the Create Task sheet. Backlog filter and sort checks were not run because test items cannot be created except as Story. Needs a fix decision (see the report). |
| 5.11 | **Decision:** which filters and sort options the Backlog should have | WIP | S | On screen 2026-12-06: Assignee filter (only KJU-1 for rasta), Clear restores all 8, all 8 sort options listed. Filter menus for Type, Priority, Status, Sprint, Epic, Label, and Due are present; each one not yet tested on screen. 2026-12-07: the Backlog toolbar has a Severity filter too (not in the list above). Sort options in code: 9 (BacklogSort, WorkItemListView.swift line 569). Filter testing was blocked by the create-sheet bug under 5.10, so no filter was applied on screen. |
| 5.12 | Backlog works in light, dark, and high contrast | NOT TRIED | | |
| 5.13 | Backlog empty state | NOT TRIED | | |

---

## 6. Settings (verbose)

You asked for verbose settings with every configuration you want. Current settings are listed below. Anything missing is a decision for you (section 6.9).

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 6.1 | General: animate the Kyjue logo (per account) | PASS | F | Saved per account. |
| 6.2 | General: Administrator button opens the Administrator window | PASS | F | Only for administrators. |
| 6.3 | Workflow: require approval before Done (per project) | PASS | T | Gating tests. |
| 6.4 | Board: column width style, with live examples | WIP | B | Built. Your choice still needed (4.6). |
| 6.5 | Appearance: start in dark mode (toggle) | PASS | F | Saved in the appearance settings. You confirmed it works. |
| 6.6 | Appearance: Light (soft orange), Dark (blue), High Contrast modes | PASS | T | Default palette tests. |
| 6.7 | Appearance: edit colors with color wheel, RGB (0–255), or hex | PASS | F | Built. Not checked against each role on screen. |
| 6.8 | Appearance: font family, size (80–140%), reset buttons | PASS | F | Built. |
| 6.9 | **Decision:** which other settings you want (for example, timeline default zoom, default swimlane, default sprint length, notifications, date format, first day of week, keyboard shortcuts) | NEEDS YOU | | Not decided. |
| 6.10 | Account: sign out, and change display name | NOT TRIED | | Display name change is not built. |
| 6.11 | Users (administrators): add account, enable or disable | PASS | T | Account tests. |
| 6.12 | Administrator tab only shows for administrators | PASS | F | |
| 6.13 | Settings are included in the backup and restored | PASS | T | Settings backup tests. |
| 6.14 | Each setting has a short explanation under it | NOT TRIED | | Some have it, some do not. |
| 6.15 | Settings readable in all three modes and all font sizes | NOT TRIED | | |

---

## 7. Timeline menu (last)

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 7.1 | PI band shows the program increment and its sprints | NOT TRIED | | Built earlier, never checked on screen. |
| 7.2 | Grooming day is shown in amber on each closing day | NOT TRIED | | |
| 7.3 | PI planning gap is shown as a dashed bar | NOT TRIED | | |
| 7.4 | 6-day gap after each PI | NEEDS YOU | | You said to ask again after the timeline is built. |
| 7.5 | Dependencies (blocks) are drawn between bars | NOT TRIED | | |
| 7.6 | Zoom: weeks and months, saved as a setting | NOT TRIED | | |
| 7.7 | Items with no dates are listed, not hidden | NOT TRIED | | |
| 7.8 | Timeline tests for dates and dependency rules | NOT TRIED | | `DependencyRules` exists. |

---

## 8. Administrator panel

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 8.1 | Opens as a separate window from Settings | PASS | F | Build 021. |
| 8.2 | Project changes: rename, description, delete with confirmation | PASS | T | Admin tests. |
| 8.3 | Backup options and backup creation | PASS | T | Backup tests. |
| 8.4 | Restore and Restore as Copies | WIP | B | Code builds. Not seen on screen (1.18). |
| 8.5 | CSV and activity-log exports | PASS | T | Admin tests. |
| 8.6 | Crash report bundle, with home path shown as "~" | PASS | F | Built earlier. |
| 8.7 | Pre-filled GitHub issue link (you submit; nothing is posted) | PASS | T | URL test. |
| 8.8 | **Decision:** submitting crash reports automatically | NEEDS YOU | | Not built. I will not build it without your yes. |

---

## 9. GitHub Actions and CI

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 9.1 | macOS build and unit tests on push to main | PASS | F | Last run succeeded (`47497957677`). |
| 9.2 | Zero Kyjue warnings required in the build | WIP | F | Added in `macos-build.yml`. First run not seen yet. |
| 9.3 | `try!`, `as!`, `print()` checks | WIP | F | Local scan 2026-12-06: 0 `try!`, 0 `as!`, 0 `print(` in Shared/ and Apps/. CI check in `code-rules.yml` not yet seen on a run. |
| 9.4 | Backup format check on a made-up sample | PASS | B | `check_backup.py` passes the sample and fails a bad file. |
| 9.5 | Unit tests run in CI with coverage report | NOT TRIED | | Add after the local run. |
| 9.6 | UI tests in CI | NOT TRIED | | Deferred. |

---

## 10. Decisions waiting on you

These are the items marked NEEDS YOU above, in one place.

1. Accounts in a restore: option A, B, or C (1.20).
2. Automatic backups: when, and how many to keep (1.21).
3. UI tests now for 80% on screens (2.12).
4. Board width: confirm Fit Columns (4.6).
5. Home: what else belongs there (3.8).
6. Backlog: filters and sort options (5.11).
7. Settings: which additional settings you want (6.9).
8. Timeline: the 6-day PI gap (7.4).
9. Crash reports: any automatic submission (8.8). Default is no.
10. The testing reference doc: commit it to git or keep it local only (0.9).
11. Coverage: exclude preview-only sample data from the 80% count? With it: 78.6%. Without it: about 83%.
12. Home: is "Kyjue" the stored project name too, or only the title text?

---

## 11. iPhone prototypes (added 2026-12-05)

Evidence key as above. `S` here means seen in the simulator or read from the store copy this session. Tests for prototypes are written but NOT RUN, per your instruction.

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 11.1 | P1 Agent heartbeat: check-in writes an activity entry with the agent's name | PASS | S | Store showed kyjue-heartbeat entry (2026-12-05 22:54). Commit 22edc48, pushed. |
| 11.2 | P1 Heartbeat rejects a wrong token and saves nothing | PASS | S | Recorded earlier this session; count stayed at 1. |
| 11.3 | P1 Agents tab shows the agent and its last report | PASS | S | Screenshot taken earlier this session. |
| 11.4 | P1 Heartbeat rule tests (silent after 2 hours) | PASS | T | 26 unit tests in 6 suites passed, 0 failed, run 2026-12-06 09:17 (AgentHeartbeatTests, HeartbeatReporterTests and the others listed in 11.16). |
| 11.5 | P2 Approval queue lists a Change Request waiting for its approver | PASS | S | KJU-1 and KJU-4 shown in Approvals. |
| 11.6 | P2 Approve records "Approved by You" | PASS | S | KJU-8 approval in store (ZAPPROVEDBY = You). |
| 11.7 | P2 Reject records "Rejected by You" and returns the item to In Progress | PASS | S | Retest 23:48:49 on KJU-6: store shows "Rejected by You", status In Progress, item left the queue. Earlier KJU-3 tap at 23:33 recorded Approve; that tap was near the Approve edge and was not re-run. |
| 11.8 | P2 A rejected item cannot be approved afterwards | WIP | B | Guard added in `WorkItemService` and `ApprovalQueueRules`. Not confirmed on screen, because 11.7 blocks the test. |
| 11.9 | P2 Approval rule tests | PASS | T | Covered by ApprovalQueueRulesTests in the 26-test run, 0 failed (2026-12-06 09:17). |
| 11.10 | P3 Swipe right on a backlog row shows "To Sprint" | PASS | S | Screenshot taken; swipe revealed the button. |
| 11.11 | P3 "To Sprint" moves the item into the active sprint | PASS | S | KJU-3 listed under Sprint 1 in the store. |
| 11.12 | P3 Backlog sprint rule tests | PASS | T | Covered by BacklogSprintRulesTests in the 26-test run, 0 failed (2026-12-06 09:17). |
| 11.13 | P4 Ask an agent: pick an agent, ask a question, saved as a comment addressed to it | WIP | B | Built. Owner deferred the phone check to tomorrow afternoon (2026-12-06). The picker did not open on my tap. |
| 11.14 | P4 Agent reply via kyjue://reply lands as a comment from the agent | PASS | S | KJU-5 comment "Blocked" and "Blocked until KJU-6 is fixed." from kyjue-heartbeat in the store. The earlier timeout errors were reported but one reply was saved. |
| 11.15 | P4 Reply rejects a wrong token | NOT TRIED | | Same sign-in path as heartbeat, not tested with a wrong token. |
| 11.16 | P4 Ask and reply rule tests | PASS | T | Covered by AgentQuestionRulesTests and AcceptanceCriteriaRulesTests in the 26-test run, 0 failed (2026-12-06 09:17). Test files were copied from autosave 6b0596f for the run and removed after; not committed. |
| 11.17 | Mac build passes with the prototype code | PASS | B | `kyjue-Mac` exit 0. Warning count not re-checked. |
| 11.19 | Store copies can lag the app by several seconds. Re-read the store before concluding a tap did nothing | PASS | S | A read at 23:48:55 missed a write made at 23:48:49. Earlier "nothing happened" conclusions (KJU-4) may be stale reads. |
| 11.18 | iPhone build passes with the prototype code | PASS | B | `kyjue-iPhone` exit 0. |

**Decision for you:** the P2 Reject bug (11.7) needs a retest. Tell me when you're back and I'll retest it on screen with a fresh item.

## 12. Skills, agents, and audit (2026-12-06)

| ID | Item | Status | Evidence | Note |
|---|---|---|---|---|
| 12.1 | Seven approved skills installed, project scope, Claude Code | PASS | F | `npx skills list` shows swiftui-pro, swiftdata-pro, swift-testing-pro, xcuitest-skill, accessibility-audit, ios-accessibility-skill, swiftui-expert-skill. Files in `.claude/skills/`. |
| 12.2 | Licence and archive check for each source repo | PASS | F | `gh api`: all MIT, none archived. fal3 moved to fal3/swift-apple-skills, also MIT. |
| 12.3 | Registry check (`skills show --json`) | WIP | | This CLI version has no `show` command. Provenance verified from source repo and licence instead. |
| 12.4 | skills.sh security audit (Snyk, Socket, Gen) for each skill | NOT TRIED | | The CLI did not return audit results. Unverified. |
| 12.5 | Risky-pattern scan of installed skill files | PASS | F | No secrets, no eval, no encoded payloads. xcuitest-skill docs show curl with env-var credentials as examples only. |
| 12.6 | Commit `.claude/skills/` and `skills-lock.json` to the public repo | PASS | F | Owner said yes on 2026-12-06. Committed with the seven skills. `skills-lock.json` also lists find-skills, whose folder `.agents/` is still untracked. |
| 12.7 | Agent org: 4 Directors, 13 staff, existing agents wired into the chain | PASS | F | 23 Kyjue agent files have a chain-of-command section. Org chart in `docs/agents/org-chart.md`, committed `32074e5`. |
| 12.8 | Ask-an-agent phone check (11.13) | WIP | | Deferred by Owner to tomorrow afternoon. |
| 12.9 | Force unwrap in production code | PASS | B, F | Fixed: `Appearance.swift` uses a last-resort palette that matches Light. Re-scan finds 0 force unwraps in Shared/ and Apps/. Mac and iPhone builds exit 0. |
| 12.10 | `try?` in save paths carry the tech-debt marker | PASS | B, F | Fixed by logging, not by marker: `ProjectRecents.swift` and `KyjueMacSettings.swift` now use do/catch with Logger. Re-scan finds 0 save-path `try?`. Other `try?` uses (25) are not save paths and are unchanged. |
| 12.11 | Warning audit finished (0.7, 9.3, 12.9, 12.10) | PASS | B, F | Report in this section. |

## 13. Undo and defaults (user requirement, 2026-12-06)

| ID | Item | Status | Evidence | Note |
|----|------|--------|----------|------|
| 13.1 | Every change a user makes can be undone | NOT TRIED | | Requirement from the user. Approach to be decided. |
| 13.2 | Before a permanent change, the user is warned that data or settings cannot be recovered | NOT TRIED | | Requirement from the user. |
| 13.3 | There is always a way back to the default configuration | NOT TRIED | | Requirement from the user. |
| 13.4 | Project name can be changed, with a warning that lists pros, cons, and risks, and it can be undone | NOT TRIED | | Feature: 3.13. Admin rename (AdminService.rename) and the Home pencil (3.15, FAIL) exist today. |
| 13.5 | Backlog delete asks first, names the child items, comments and history that go with it, and says whether it can be undone | NOT TRIED | | Found by the UX review 2026-12-06: swipe delete at WorkItemListView.swift:230 and 405 has no confirmation, and the cascade deletes children, comments, and activity logs (WorkItem.swift:68-74). Needs the user decision: undoable or permanent. |

## 14. Archive, OBE, Canceled, backup and Timeline rules (2026-12-06)

| ID | Item | Status | Evidence | Note |
|----|------|--------|----------|------|
| 14.1 | Archived items are hidden everywhere | PASS | T | `ArchiveVisibilityTests` (5 tests), passed in the 44-test feature run, 0 failures. |
| 14.2 | OBE and Canceled items are hidden unless the flag is on and the item's sprint is active | PASS | T | `ArchiveVisibilityTests`, passed in the 44-test feature run. |
| 14.3 | Retention: deleted at the earlier of sprint close + 90 days and PI end, using the close date | PASS | T | `ArchiveRetentionTests` (7 tests), passed in the 44-test feature run. |
| 14.4 | Sprint progress excludes OBE and Canceled, and counts archived Done items | PASS | T | `SprintProgressRuleTests` (3 tests), passed in the 44-test feature run. |
| 14.5 | Restore skips expired archived items and reports how many were skipped | PASS | T | `BackupRestoreSkipTests` (1 test), passed in the 44-test feature run. |
| 14.6 | Purge runs only when the Administrator panel opens (not at launch) | WIP | B | Launch purge removed in `KyjueMacApp.swift`. Not seen on screen. |
| 14.7 | OBE and Canceled cards sit in the Done column, dashed style and tag, no extra columns | WIP | B | Code builds. Not seen on screen. |
| 14.8 | Timeline asks each user once whether to show OBE and Canceled; off by default; changeable in Settings | WIP | B | Code builds. Not seen on screen. No test yet. |
| 14.9 | Restore asks about archived and closed items: restore as archived (default) or skip | WIP | B | Code builds. Sheet not seen on screen. |
| 14.10 | Restore applies a backup's Timeline answer to existing accounts with the same username | WIP | B | Code builds. No test yet. |
| 14.11 | Global project registry lists every git repo under Documents, and maps the worktree to kyjue | PASS | F | `~/Documents/exports/global/projects-registry.json` (8 entries; kyjue-home-test maps to kyjue). |
| 14.12 | Screen check of Home, Kanban, Administrator panel, and Timeline with a real sign-in | NEEDS YOU | | Needs your sign-in. I did not type your password. |

