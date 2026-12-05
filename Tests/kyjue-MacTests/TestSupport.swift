import Foundation
import SwiftData
@testable import Kyjue

/// Shared helpers for the unit tests: an in-memory store, a throwaway folder, and an isolated UserDefaults suite.
@MainActor
enum TestSupport {
    /// Containers must stay alive while their contexts are used, or SwiftData traps on the first insert.
    /// Tests keep each container here until the test process exits.
    private static var retainedContainers: [ModelContainer] = []

    /// A context on a fresh in-memory store. The store is kept alive for the rest of the test run.
    static func makeContext() throws -> ModelContext {
        let container = try makeContainer()
        retainedContainers.append(container)
        return container.mainContext
    }

    static func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Project.self, WorkItem.self, ItemComment.self, ActivityLog.self,
            WorkItemLink.self, Sprint.self, ProgramIncrement.self, AppUser.self
        ])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    /// A fresh empty folder. The caller removes it when done.
    nonisolated static func makeTemporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "kyjue-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Settings storage that no other test or the running app can see.
    nonisolated static func makeDefaults() -> UserDefaults {
        let suite = "kyjue.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    static func makeProject(in context: ModelContext, name: String = "Alpha", key: String = "ALP") -> Project {
        let project = Project(name: name, key: key)
        context.insert(project)
        return project
    }

    /// A date at a fixed offset from a reference day, so date tests do not depend on the clock.
    static func day(_ offset: Int, from base: Date = TestSupport.referenceDay) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: base) ?? base
    }

    static let referenceDay: Date = {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 3
        parts.day = 2
        parts.hour = 9
        return Calendar.current.date(from: parts) ?? Date(timeIntervalSince1970: 0)
    }()
}
