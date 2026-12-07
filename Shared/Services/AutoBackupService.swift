import Foundation
import SwiftData
import OSLog

/// Automatic backups. Purpose: keep a recent copy of Kyjue's data without anyone asking for one.
///
/// - One backup when the app quits (`backUpAtQuit`, called from the quit notification in KyjueMacApp).
/// - One backup each day while the app runs: the app checks once an hour and backs up when the newest
///   automatic backup is more than 24 hours old. A check also runs at launch.
/// - Automatic backups go in the same folder as manual backups (~/Documents/kyjue-admin/backups), with the
///   name prefix `kyjue-auto-backup-`. Only the newest 10 are kept. Deletion touches only files with that prefix,
///   so manual backups and any other file are never deleted here.
/// - Backups need an administrator signed in (the same rule as manual backups). With no administrator signed in,
///   the backup is skipped and the next check tries again.
@MainActor
final class AutoBackupService {
    static let shared = AutoBackupService()

    /// Name prefix that marks a file as an automatic backup. Manual backups use "kyjue-backup-" and are not matched.
    static let filePrefix = "kyjue-auto-backup-"
    static let keepLatest = 10
    static let checkInterval: TimeInterval = 60 * 60
    static let maximumAge: TimeInterval = 24 * 60 * 60

    private static let log = Logger(subsystem: "org.kyjue", category: "backup")
    private var context: ModelContext?
    private var loop: Task<Void, Never>?

    /// Starts the hourly check. Does nothing when already started. Not called for UI test runs (temporary store).
    func start(context: ModelContext) {
        guard loop == nil else { return }
        self.context = context
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.backUpIfDue()
                try? await Task.sleep(for: .seconds(Self.checkInterval))
            }
        }
    }

    /// One automatic backup when the app quits. Does nothing when the scheduler was never started.
    func backUpAtQuit(now: Date = .now) {
        guard let context else { return }
        makeBackup(context: context, now: now, reason: "quit")
    }

    /// Backs up when the newest automatic backup is more than 24 hours old (or none exists).
    private func backUpIfDue(now: Date = .now) {
        guard let context else { return }
        let lastBackup = Self.automaticBackups().first.map(Self.modified) ?? .distantPast
        guard now.timeIntervalSince(lastBackup) > Self.maximumAge else { return }
        makeBackup(context: context, now: now, reason: "daily")
    }

    private func makeBackup(context: ModelContext, now: Date, reason: String) {
        do {
            let url = try BackupService.writeBackup(
                context: context, selected: nil, options: BackupOptions(),
                now: now, fileNamePrefix: Self.filePrefix
            )
            Self.log.info("Automatic backup (\(reason, privacy: .public)) written: \(url.lastPathComponent, privacy: .public)")
            try Self.pruneAutomaticBackups(keep: Self.keepLatest)
        } catch {
            Self.log.error("Automatic backup (\(reason, privacy: .public)) skipped: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Automatic backup files only, newest first.
    static func automaticBackups() -> [URL] {
        AdminService.files(in: .backups).filter {
            $0.lastPathComponent.hasPrefix(filePrefix) && $0.pathExtension == "json"
        }
    }

    /// Deletes the oldest automatic backups beyond `keep`. Candidates are only files with the automatic prefix.
    static func pruneAutomaticBackups(keep: Int) throws {
        for url in automaticBackups().dropFirst(max(keep, 1)) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}
