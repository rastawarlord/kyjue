import Foundation
import SwiftData
import OSLog

/// Tracks the projects each account opened most recently. The list is stored on the account,
/// so every user sees their own recents.
@MainActor
enum ProjectRecents {
    static let limit = 3
    private static let log = Logger(subsystem: "org.kyjue", category: "recents")

    /// Moves `project` to the front of the account's recent list and saves it.
    static func record(_ project: Project, for user: AppUser?, context: ModelContext) {
        guard let user else { return }
        let id = project.id.uuidString
        let updated = [id] + user.recentProjectIDs.filter { $0 != id }
        user.recentProjectIDs = Array(updated.prefix(limit))
        do {
            try context.save()
        } catch {
            log.error("Saving recent projects failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Resolves the stored IDs to projects, newest first. IDs whose project was deleted are skipped.
    static func projects(for user: AppUser?, among all: [Project]) -> [Project] {
        guard let user else { return [] }
        let byID = Dictionary(all.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        return user.recentProjectIDs.compactMap { byID[$0] }.prefix(limit).map { $0 }
    }
}
