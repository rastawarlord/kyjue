# Undo history contract

Shared by the history builder, reset builder, rename builder, and permanent-warning auditor. Do not change these names without telling the commander.

## Types (Shared/Support/ChangeHistory.swift)

```swift
enum UndoStep: Codable, Equatable {
    case userDefault(key: String, previous: Data?)   // previous nil = key was absent
    case projectName(projectID: UUID, previous: String)
    case accountTextSizes(username: String, previous: String)   // restores AppUser.textSizesJSON of the named account; undo refuses unless that account is signed in (ChangeHistoryError.wrongAccountForTextSizes); record the value read before the change
    case workItemSnapshot(WorkItemSnapshot)   // rebuilds a deleted work item with children, comments, activity, links, work logs, custom field values; snapshot taken before the delete (Shared/Support/WorkItemSnapshot.swift)
}
enum ChangeKind: String, Codable { case undoable, permanent }
struct ChangeEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let actor: String
    let summary: String      // plain language, e.g. "Renamed project from Kyjue Project to Acme"
    let kind: ChangeKind
    let steps: [UndoStep]    // empty when kind == .permanent
    var undone: Bool
}
@MainActor @Observable final class ChangeHistory {
    static let shared: ChangeHistory
    private(set) var entries: [ChangeEntry]          // newest first
    func record(_ summary: String, actor: String, steps: [UndoStep])
    func recordPermanent(_ summary: String, actor: String)
    func undo(_ entry: ChangeEntry, projectContext: ModelContext?) throws
    func clearHistory()
}
```

## Rules
- Persist to Application Support/org.kyjue/change-history.json. Cap at 500 entries. Errors go to Logger (subsystem org.kyjue, category history).
- Only `.undoable` entries that are not yet `undone` can be undone. Undo writes the inverse steps in reverse order, marks the entry undone, and records a permanent entry "Undid: <summary>".
- Permanent changes must be warned about before they happen. Their warning says what cannot be recovered.
- No `try!`, no force unwraps, no `print`. Swift 6 strict concurrency.
- Encoding rule (added 2026-12-06): every `previous` Data value in a userDefault step is a binary property-list encoding of the value that `UserDefaults.standard.object(forKey:)` returned. Encode with PropertyListSerialization.data(fromPropertyList:format: .binary, options: 0). Undo decodes with PropertyListSerialization.propertyList(from:options:format:) and writes the result back with set(_:forKey:). Absent key = previous nil, undo calls removeObject(forKey:).
- After any undo that touches an appearance key, call AppearanceStore.shared.reloadFromDefaults() and adoptUserTextSizes(...) so the screen matches the restored value.
- Restore of settings from a backup: record ONE undoable entry whose steps are the previous values of every key the restore overwrites, before the restore runs.
- Never write the project's former name. Use Kyjue.

## Reset rule
- Each settings page has a "Reset to Defaults" action. It records ONE undoable entry whose steps hold the previous value of every key it changes, so reset itself can be undone.
- Defaults come from the same place the app reads them. Never hard-code a second copy.

## Build rule
- Only the commander runs xcodebuild. Agents do not build, do not run unit tests, and do not commit or push.
