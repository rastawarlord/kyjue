# iPad app design (approved 2026-12-05)

## Intent
Bring the Kyjue iPad app to the same feature set as the macOS app, with layouts that fit every iPad size and both orientations.

## Goals
- Every feature in the Mac app works on iPad: sign-in, all roles, board, backlog, timeline, sprints, work logs, burndown, custom fields, settings.
- Admin (approach A, chosen by the user): admin panel and account management work; backups are written in the app and shared through the iPad share sheet (Files, Mail, AirDrop).
- Portrait (compact) shows the core views with the sidebar as an overlay; landscape (regular) shows the full split view.
- Rotation: the app follows iPadOS rotation by default. Each account can lock the app to Automatic, Portrait, or Landscape; the choice is saved with the account and applied at sign-in.

## Non-goals (this round)
- iPhone and Watch. Device-to-device sync (approach not yet chosen).
- visionOS.

## Anti-goals
- A Mac-only path left in the iPad build, or a crash on launch.

## Constraints
- Shared code (`Shared/`) stays one codebase for Mac and iPad. Platform code is behind `#if os(...)`.
- No force unwraps or `try!`. `Logger`, not `print`. Swift 6 strict concurrency.
- Schema change (`AppUser.orientationLock`) must add a default so an existing store migrates. The migration test is still open (CLAUDE.md rule 7).

## Approaches considered
1. Full admin with share-sheet backups (chosen).
2. Admin accounts only, no backups on iPad (rejected by the user).

## Design
- `OrientationLock` (`Shared/Support/OrientationLock.swift`, iOS only): enum Automatic/Portrait/Landscape with the matching interface-orientation mask. Applied with `requestGeometryUpdate` and `setNeedsUpdateOfSupportedInterfaceOrientations`.
- `KyjueAppDelegate` (iPad app): returns the current mask from `supportedInterfaceOrientationsFor`.
- `AppUser.orientationLock: String` (default `"automatic"`).
- `AuthSession.begin` applies the account's lock. The iOS settings sheet changes it.
- `RootView`: the gear button is `SettingsLink` on macOS and a sheet with an iOS settings view elsewhere.
- Admin: `NSWorkspace` calls are macOS-only; on iOS, backups use `ShareLink`/`fileExporter`. `AdminService` and `BackupService` compile on iOS with paths resolved per platform.
- Layout: `NavigationSplitView` with `columnVisibility` following size class. Compact width shows the sidebar as an overlay.

## Builder questions (answered by the design)
- Simulator: iPad Pro 13-inch (M5), iOS 26.5.
- Orientation default for a new account: Automatic.
