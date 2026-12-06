import Foundation
import Observation
import OSLog
import SwiftData

/// One reversible piece of a change. Each step holds the value to put back.
enum UndoStep: Codable, Equatable {
    /// Restores a UserDefaults key. `previous` nil means the key was absent, so undo removes it.
    case userDefault(key: String, previous: Data?)
    /// Restores a project's name.
    case projectName(projectID: UUID, previous: String)
    /// Restores the text sizes (AppUser.textSizesJSON) of the account named `username`. Undo only runs when that account is signed in. Record it with the value read before the change.
    case accountTextSizes(username: String, previous: String)
    /// Rebuilds a deleted work item with its children, comments, activity, links, work logs and custom field values.
    /// Taken before the delete. Undo refuses if the item is already present or its project is gone.
    case workItemSnapshot(WorkItemSnapshot)
}

/// `undoable` entries can be reverted. `permanent` entries cannot, and they have no steps.
enum ChangeKind: String, Codable {
    case undoable
    case permanent
}

/// One line in the Change History.
struct ChangeEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let actor: String
    /// Plain language, for example "Renamed project from Kyjue Project to Acme".
    let summary: String
    let kind: ChangeKind
    /// Empty when `kind` is `.permanent`.
    let steps: [UndoStep]
    var undone: Bool
}

/// Why an undo was refused.
enum ChangeHistoryError: Error, LocalizedError, Equatable {
    case entryNotFound
    case notUndoable
    case alreadyUndone
    case projectNotFound(UUID)
    case missingProjectContext
    case previousValueUnreadable(key: String)
    case accountNotSignedIn
    case wrongAccountForTextSizes(username: String)
    case accountSaveUnavailable(username: String)
    case saveFailed
    case workItemAlreadyExists(UUID)
    case snapshotRestoreFailed

    var errorDescription: String? {
        switch self {
        case .entryNotFound:
            "That change is no longer in the history."
        case .notUndoable:
            "This change cannot be undone."
        case .alreadyUndone:
            "This change has already been undone."
        case .projectNotFound(let id):
            "The project for this change no longer exists (\(id.uuidString))."
        case .missingProjectContext:
            "The project data is not available, so this change cannot be undone right now."
        case .previousValueUnreadable(let key):
            "The saved value for \(key) could not be read, so this change cannot be undone right now."
        case .accountNotSignedIn:
            "Sign in to the account that made this change to undo it."
        case .wrongAccountForTextSizes(let username):
            "Sign in as \(username) to undo this change to text sizes."
        case .accountSaveUnavailable(let username):
            "The account \(username) is not connected to the data store, so its text sizes cannot be restored right now."
        case .saveFailed:
            "The change could not be saved, so nothing was undone."
        case .workItemAlreadyExists(let id):
            "A work item with ID \(id.uuidString) is already in the project, so the deleted item cannot be restored."
        case .snapshotRestoreFailed:
            "The deleted work item could not be rebuilt, so nothing was undone."
        }
    }
}

/// Keeps the recent change history and undoes undoable changes.
///
/// Stored as JSON in Application Support/org.kyjue/change-history.json, capped at 500 entries.
@MainActor
@Observable
final class ChangeHistory {
    static let shared = ChangeHistory()

    /// Most entries kept. The oldest are dropped first.
    static let maxEntries = 500

    private static let log = Logger(subsystem: "org.kyjue", category: "history")

    /// Newest first.
    private(set) var entries: [ChangeEntry]
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        let url = fileURL ?? Self.defaultFileURL()
        self.fileURL = url
        self.entries = Self.load(from: url)
    }

    // MARK: - Recording

    /// Records a change that can be undone with `steps`.
    func record(_ summary: String, actor: String, steps: [UndoStep]) {
        append(ChangeEntry(
            id: UUID(),
            date: .now,
            actor: actor,
            summary: summary,
            kind: .undoable,
            steps: steps,
            undone: false
        ))
    }

    /// Records a change that cannot be undone. Callers must warn the user before making it.
    func recordPermanent(_ summary: String, actor: String) {
        append(ChangeEntry(
            id: UUID(),
            date: .now,
            actor: actor,
            summary: summary,
            kind: .permanent,
            steps: [],
            undone: false
        ))
    }

    // MARK: - Undo

    /// Reverts an undoable entry. Order: every refusal is checked first (account, saved values, projects),
    /// then the models change in memory and are saved, and only after a successful save are the
    /// UserDefaults values written. A failed save puts the in-memory values back and throws, so the
    /// entry is not marked undone and no "Undid: ..." entry is recorded.
    func undo(_ entry: ChangeEntry, projectContext: ModelContext?) throws {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else {
            throw ChangeHistoryError.entryNotFound
        }
        let current = entries[index]
        guard current.kind == .undoable else { throw ChangeHistoryError.notUndoable }
        guard !current.undone else { throw ChangeHistoryError.alreadyUndone }

        // Account text sizes belong to one named account. Everything that can refuse the undo is checked
        // here, before anything changes: the account must be signed in, match the entry, and have a store to save to.
        var textSizeAccount: AppUser?
        var textSizePrevious: String?
        for case let .accountTextSizes(username, previous) in current.steps where textSizeAccount == nil {
            guard let signedIn = AuthSession.shared.current else {
                throw ChangeHistoryError.accountNotSignedIn
            }
            guard signedIn.username == username else {
                throw ChangeHistoryError.wrongAccountForTextSizes(username: username)
            }
            guard signedIn.modelContext != nil else {
                throw ChangeHistoryError.accountSaveUnavailable(username: username)
            }
            textSizeAccount = signedIn
            textSizePrevious = previous
        }

        // Decode every saved value before anything changes, so a bad value stops the undo cleanly.
        var decodedDefaults: [Int: Any] = [:]
        for (stepIndex, step) in current.steps.enumerated() {
            if case let .userDefault(key, previous?) = step {
                decodedDefaults[stepIndex] = try Self.decodePreviousValue(previous, key: key)
            }
        }

        var projectsByID: [UUID: Project] = [:]
        let needsProjects = current.steps.contains { step in
            if case .projectName = step { return true }
            return false
        }
        if needsProjects {
            guard let context = projectContext else { throw ChangeHistoryError.missingProjectContext }
            for case let .projectName(projectID, _) in current.steps where projectsByID[projectID] == nil {
                let descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.id == projectID })
                guard let project = try context.fetch(descriptor).first else {
                    throw ChangeHistoryError.projectNotFound(projectID)
                }
                projectsByID[projectID] = project
            }
        }

        // Work item snapshots: every check runs here, before anything changes.
        var snapshots: [WorkItemSnapshot] = []
        for case let .workItemSnapshot(snapshot) in current.steps {
            snapshots.append(snapshot)
        }
        var snapshotContext: ModelContext?
        if !snapshots.isEmpty {
            guard let context = projectContext else { throw ChangeHistoryError.missingProjectContext }
            for snapshot in snapshots {
                try snapshot.checkCanRestore(in: context)
            }
            snapshotContext = context
        }

        // Re-check the account at the moment of change. Nothing has been written yet, so a mismatch still stops cleanly.
        if let account = textSizeAccount, AuthSession.shared.current !== account {
            throw ChangeHistoryError.wrongAccountForTextSizes(username: account.username)
        }

        // Snapshot the in-memory values first, so a failed save can put every one of them back.
        let originalNames: [(Project, String)] = projectsByID.values.map { ($0, $0.name) }
        let originalTextSizes = textSizeAccount?.textSizesJSON

        // Change the models in memory, in reverse step order, the same as before.
        for step in current.steps.reversed() {
            switch step {
            case .userDefault, .workItemSnapshot:
                continue
            case let .projectName(projectID, previous):
                projectsByID[projectID]?.name = previous
            case let .accountTextSizes(_, previous):
                textSizeAccount?.textSizesJSON = previous
            }
        }

        // Rebuild the deleted work items. If a rebuild fails, the items already rebuilt are removed again.
        var restoredItems: [WorkItem] = []
        if let context = snapshotContext {
            do {
                for snapshot in snapshots {
                    let rebuilt = try snapshot.restore(into: context)
                    restoredItems.append(contentsOf: rebuilt)
                }
            } catch {
                Self.log.error("Rebuilding the deleted work items failed: \(error.localizedDescription, privacy: .public)")
                WorkItemSnapshot.discard(restoredItems, in: context)
                rollBack(originalNames, account: textSizeAccount, textSizes: originalTextSizes, restored: [], context: nil)
                throw ChangeHistoryError.snapshotRestoreFailed
            }
        }

        // Save the models BEFORE any UserDefaults write. If a save throws, put the in-memory values back and stop.
        let needsSave = needsProjects || snapshotContext != nil
        if needsSave, let context = projectContext {
            do {
                try context.save()
            } catch {
                Self.log.error("Saving the project after undo failed: \(error.localizedDescription, privacy: .public)")
                rollBack(originalNames, account: textSizeAccount, textSizes: originalTextSizes, restored: restoredItems, context: snapshotContext)
                throw ChangeHistoryError.saveFailed
            }
        }
        if let accountContext = textSizeAccount?.modelContext {
            do {
                try accountContext.save()
            } catch {
                Self.log.error("Saving the text sizes after undo failed: \(error.localizedDescription, privacy: .public)")
                rollBack(originalNames, account: textSizeAccount, textSizes: originalTextSizes, restored: restoredItems, context: snapshotContext)
                // The project save may already have succeeded, so save the rolled-back names again.
                if needsSave, let context = projectContext {
                    do {
                        try context.save()
                    } catch {
                        Self.log.error("Re-saving the project after a failed undo also failed: \(error.localizedDescription, privacy: .public)")
                    }
                }
                throw ChangeHistoryError.saveFailed
            }
        }

        // Every save succeeded. Only now write the UserDefaults values.
        for (stepIndex, step) in current.steps.enumerated().reversed() {
            if case let .userDefault(key, previous) = step {
                if previous != nil, let value = decodedDefaults[stepIndex] {
                    UserDefaults.standard.set(value, forKey: key)
                } else {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }
        }
        if let previous = textSizePrevious {
            AppearanceStore.shared.adoptUserTextSizes(previous)
        }

        let touchesAppearance = current.steps.contains { step in
            if case let .userDefault(key, _) = step { return key == KyjueSettingsKey.appearance }
            return false
        }
        if touchesAppearance {
            // The store keeps its choices in memory. Re-read them, and the signed-in account's text sizes,
            // the same way Reset to Defaults does, so the screen matches the restored value.
            AppearanceStore.shared.reloadFromDefaults()
            AppearanceStore.shared.adoptUserTextSizes(AuthSession.shared.current?.textSizesJSON ?? "")
        }

        entries[index].undone = true
        let actor = AuthSession.shared.current?.username ?? "Unknown"
        recordPermanent("Undid: \(current.summary)", actor: actor)
    }

    /// Puts the in-memory project names and account text sizes back to the values they had before undo ran,
    /// and removes any work items that undo rebuilt.
    private func rollBack(
        _ names: [(Project, String)],
        account: AppUser?,
        textSizes: String?,
        restored: [WorkItem],
        context: ModelContext?
    ) {
        for (project, name) in names {
            project.name = name
        }
        if let account, let textSizes {
            account.textSizesJSON = textSizes
        }
        if let context, !restored.isEmpty {
            WorkItemSnapshot.discard(restored, in: context)
        }
    }

    /// Removes every entry from the history. It does not undo anything.
    func clearHistory() {
        entries = []
        save()
    }

    // MARK: - Storage

    private func append(_ entry: ChangeEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.maxEntries {
            entries.removeLast(entries.count - Self.maxEntries)
        }
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.log.error("Saving change history failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func load(from url: URL) -> [ChangeEntry] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([ChangeEntry].self, from: data)
        } catch {
            Self.log.error("Reading change history failed: \(error.localizedDescription, privacy: .public)")
            // Move the unreadable file aside so the next save does not overwrite it.
            let aside = url.deletingLastPathComponent().appendingPathComponent("change-history.unreadable.json")
            do {
                if FileManager.default.fileExists(atPath: aside.path) {
                    try FileManager.default.removeItem(at: aside)
                }
                try FileManager.default.moveItem(at: url, to: aside)
            } catch {
                Self.log.error("Moving unreadable change history aside failed: \(error.localizedDescription, privacy: .public)")
            }
            return []
        }
    }

    /// Turns a stored binary property list back into the value UserDefaults returned when it was saved.
    private static func decodePreviousValue(_ data: Data, key: String) throws -> Any {
        do {
            return try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            log.error("Decoding the previous value for \(key, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            throw ChangeHistoryError.previousValueUnreadable(key: key)
        }
    }

    private static func defaultFileURL() -> URL {
        let base: URL
        do {
            base = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        } catch {
            log.error("Locating Application Support failed: \(error.localizedDescription, privacy: .public)")
            base = FileManager.default.temporaryDirectory
        }
        return base
            .appendingPathComponent("org.kyjue", isDirectory: true)
            .appendingPathComponent("change-history.json")
    }
}
