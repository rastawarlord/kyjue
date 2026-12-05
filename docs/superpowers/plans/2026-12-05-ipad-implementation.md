# iPad app implementation plan

> **For agentic workers:** Executed natively in this session (the user asked to keep building and will check in). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the Kyjue iPad app with the Mac app's features, adaptive layouts, and an in-app orientation lock.

**Architecture:** Shared SwiftUI code with `#if os(...)` for the few platform differences. The iPad target gets a full model list, an app delegate for orientation, and an iOS settings sheet.

**Tech Stack:** SwiftUI, SwiftData, Swift Charts, XcodeGen, Xcode 26 iPad simulator (iOS 26.5).

**Spec:** `docs/superpowers/specs/2026-12-05-ipad-design.md`

## Global Constraints
- No force unwraps or `try!` in production code; use `Logger`, not `print`.
- Swift 6 strict concurrency; UI state on `@MainActor`.
- New `AppUser` property has a default value so the store migrates.
- Zero Kyjue warnings in each build.

## Tasks

### Task 1: iPad launch uses the full model list
Files: Modify `Apps/iPad/KyjuePadApp.swift`.
- [ ] Use the same model list as the Mac app (`Project, WorkItem, ItemComment, ActivityLog, WorkItemLink, WorkLogEntry, CustomFieldDefinition, CustomFieldValue, Sprint, ProgramIncrement, AppUser`).
- [ ] Build the iPad target; expect the next platform error.

### Task 2: Settings sheet on iOS
Files: Modify `Shared/Views/RootView.swift`; create `Shared/Views/IOSSettingsView.swift`.
- [ ] Wrap `SettingsLink` in `#if os(macOS)`. On iOS, a toolbar button sets `showingSettings` and a `.sheet` shows `IOSSettingsView`.
- [ ] `IOSSettingsView` (iOS only) has an Orientation section (Automatic/Portrait/Landscape) bound to the signed-in account, and a Done button.

### Task 3: Per-account orientation lock
Files: Modify `Shared/Models/AppUser.swift`; create `Shared/Support/OrientationLock.swift`; modify `Shared/Support/AuthSession.swift`; modify `Apps/iPad/KyjuePadApp.swift`.
- [ ] `AppUser.orientationLock: String = "automatic"`.
- [ ] `OrientationLock` enum (`automatic`, `portrait`, `landscape`) with `mask: UIInterfaceOrientationMask` and `static func apply(_:)` (iOS only).
- [ ] `KyjueAppDelegate` returns `OrientationLock.current.mask`; the iPad app uses `@UIApplicationDelegateAdaptor`.
- [ ] `AuthSession.begin` applies the account's lock; the settings sheet saves the choice and calls `apply`.

### Task 4: Admin and backups compile on iOS
Files: Modify `Shared/Views/AdminPanelView.swift`, `Shared/Support/UITestHooks.swift`, `Shared/Services/BackupService.swift`; remove the iPad target's excludes in `project.yml`.
- [ ] Wrap the `NSWorkspace` calls in `#if os(macOS)`; on iOS, show a `ShareLink` for the backup file.
- [ ] `UITestHooks` AppKit code behind `#if os(macOS)`.
- [ ] `BackupService` folder: macOS keeps `~/Documents/kyjue-admin/backups`; iOS uses the app's Documents folder.
- [ ] Remove the three excludes for `kyjue-iPad` in `project.yml`, then `xcodegen generate`.

### Task 5: Build and run on iPad simulator
- [ ] `xcodebuild ... -scheme kyjue-iPad -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5),OS=26.5' build` prints `BUILD SUCCEEDED`, with zero Kyjue warnings.
- [ ] Boot the simulator, install, launch, and take a screenshot in portrait and landscape.

### Task 6: Layout across sizes
- [ ] Check portrait and landscape on iPad Pro 13-inch, iPad mini, and iPad Air 11-inch in the simulator.
- [ ] Fix any clipped toolbar or sidebar issues found in the screenshots.
