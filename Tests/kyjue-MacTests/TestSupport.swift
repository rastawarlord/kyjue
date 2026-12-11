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
        return try ModelContainer(for: Schema(KyjueSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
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

    /// Signs in a throwaway administrator so admin-only services accept the test. Returns the previous
    /// saved user name, which `endAdministratorSession` puts back so the real app's settings are untouched.
    static func beginAdministratorSession() -> String? {
        let previous = UserDefaults.standard.string(forKey: "kyjue.currentUser")
        let admin = AppUser(username: "test-admin", displayName: "Test Admin", role: .administrator, passwordHash: Data(), salt: Data(), iterations: 1)
        AuthSession.shared.begin(admin)
        return previous
    }

    static func endAdministratorSession(restoring previous: String?) {
        AuthSession.shared.signOut()
        if let previous {
            UserDefaults.standard.set(previous, forKey: "kyjue.currentUser")
        } else {
            UserDefaults.standard.removeObject(forKey: "kyjue.currentUser")
        }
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
