import Foundation
import os

/// Severity of a diagnostics line. Written as the second field of each log line.
enum DiagnosticsLevel: String, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case warning = "WARNING"
    case error = "ERROR"

    /// Ordering used for the minimum-level check.
    fileprivate var rank: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warning: 2
        case .error: 3
        }
    }

    fileprivate var osType: OSLogType {
        switch self {
        case .debug: .debug
        case .info: .info
        case .warning: .default
        case .error: .error
        }
    }
}

/// On-disk diagnostics for Kyjue.
///
/// Each event is one line in `~/Library/Logs/Kyjue/kyjue.log`:
/// `<ISO8601 timestamp> <LEVEL> [<category>] <message>`
///
/// Defaults (owner has not changed them):
/// - Verbose: debug lines are written.
/// - Rotation: when the file would pass 5 MB, it is renamed to `kyjue.1.log`, replacing the previous `kyjue.1.log`.
/// - Retention: `kyjue*.log` files not modified for 14 days are deleted at launch.
///
/// Never pass passwords, agent tokens, or other secrets. Usernames are allowed.
/// Each message is written on one line; line breaks are replaced with " | ".
///
/// Every line is also mirrored to `os.Logger` (subsystem `org.kyjue`, category `diagnostics`).
/// All file work runs on one serial queue.
final class DiagnosticsLog: @unchecked Sendable {
    static let shared = DiagnosticsLog()

    /// Lines below this level are dropped. Debug is on by default (verbose).
    static let minimumLevel: DiagnosticsLevel = .debug
    static let rotationSizeBytes: UInt64 = 5 * 1024 * 1024
    static let retentionDays = 14

    /// The folder and files. Stored as constants, so they are safe to read from any thread.
    let directory: URL
    let fileURL: URL
    let rotatedFileURL: URL

    private let queue = DispatchQueue(label: "org.kyjue.diagnostics", qos: .utility)
    private let queueKey = DispatchSpecificKey<Void>()
    private let mirror = Logger(subsystem: "org.kyjue", category: "diagnostics")

    // The state below is touched only on `queue`.
    private let formatter: ISO8601DateFormatter
    private var handle: FileHandle?
    private var currentSize: UInt64 = 0

    private init() {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library", isDirectory: true)
        directory = library.appendingPathComponent("Logs/Kyjue", isDirectory: true)
        fileURL = directory.appendingPathComponent("kyjue.log")
        rotatedFileURL = directory.appendingPathComponent("kyjue.1.log")
        formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        queue.setSpecific(key: queueKey, value: ())
    }

    // MARK: - Public API

    /// Call once at launch. Prunes old logs, installs the uncaught-exception handler, and logs the launch.
    func start() {
        NSSetUncaughtExceptionHandler { exception in
            DiagnosticsLog.shared.recordUncaught(exception)
        }
        queue.async { self.pruneOldLogs() }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        log(.info, "app", "Launched Kyjue \(version) (build \(build)) on \(osVersion)")
    }

    /// Logs quit. Waits until the line is on disk, because the process may exit right after.
    func recordQuit() {
        let stamp = Date()
        onQueue { self.emit(stamp, .info, "app", "Quit Kyjue") }
    }

    func log(_ level: DiagnosticsLevel, _ category: String, _ message: String) {
        guard level.rank >= Self.minimumLevel.rank else { return }
        let stamp = Date()
        queue.async { self.emit(stamp, level, category, message) }
    }

    func debug(_ category: String, _ message: String) { log(.debug, category, message) }
    func info(_ category: String, _ message: String) { log(.info, category, message) }
    func warning(_ category: String, _ message: String) { log(.warning, category, message) }
    func error(_ category: String, _ message: String) { log(.error, category, message) }

    /// The last `count` lines of the log (rotated file first, then the current one). Used by Report a Bug.
    func recentLines(_ count: Int) -> [String] {
        let lines: [String] = onQueue {
            let previous = self.readLines(at: self.rotatedFileURL)
            let current = self.readLines(at: self.fileURL)
            return previous + current
        }
        return Array(lines.suffix(count))
    }

    // MARK: - Crash path

    /// Writes the exception before the handler returns, so the line survives a crash that follows.
    fileprivate func recordUncaught(_ exception: NSException) {
        let frames = exception.callStackSymbols.prefix(20).joined(separator: " <- ")
        let reason = exception.reason ?? "no reason given"
        let message = "Uncaught exception \(exception.name.rawValue): \(reason) | \(frames)"
        let stamp = Date()
        onQueue { self.emit(stamp, .error, "crash", message) }
    }

    // MARK: - Queue-only work

    /// Runs `work` on the queue. Runs it directly when already on the queue, so it cannot deadlock.
    private func onQueue<T>(_ work: () -> T) -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return work()
        }
        return queue.sync(execute: work)
    }

    private func emit(_ stamp: Date, _ level: DiagnosticsLevel, _ category: String, _ message: String) {
        let cleanMessage = message
            .replacingOccurrences(of: "\r\n", with: " | ")
            .replacingOccurrences(of: "\n", with: " | ")
            .replacingOccurrences(of: "\r", with: " | ")
        let line = "\(formatter.string(from: stamp)) \(level.rawValue) [\(category)] \(cleanMessage)"
        mirror.log(level: level.osType, "\(line)")
        do {
            try writeToFile(Data((line + "\n").utf8))
        } catch {
            mirror.error("Could not write the Kyjue log file: \(error.localizedDescription)")
        }
    }

    private func handleForCurrentFile() throws -> FileHandle {
        if let handle { return handle }
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        if !fileManager.fileExists(atPath: fileURL.path) {
            fileManager.createFile(atPath: fileURL.path, contents: nil)
        }
        let opened = try FileHandle(forWritingTo: fileURL)
        currentSize = try opened.seekToEnd()
        handle = opened
        return opened
    }

    private func writeToFile(_ data: Data) throws {
        var current = try handleForCurrentFile()
        if currentSize > 0, currentSize + UInt64(data.count) > Self.rotationSizeBytes {
            try? current.close()
            handle = nil
            let fileManager = FileManager.default
            if fileManager.fileExists(atPath: rotatedFileURL.path) {
                try fileManager.removeItem(at: rotatedFileURL)
            }
            try fileManager.moveItem(at: fileURL, to: rotatedFileURL)
            current = try handleForCurrentFile()
        }
        try current.write(contentsOf: data)
        currentSize += UInt64(data.count)
    }

    /// Deletes `kyjue*.log` files, other than the active file, that were not modified within the retention period.
    private func pruneOldLogs() {
        let fileManager = FileManager.default
        let cutoff = Date().addingTimeInterval(-Double(Self.retentionDays) * 24 * 60 * 60)
        let files = (try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        for url in files where url.pathExtension == "log" && url.lastPathComponent.hasPrefix("kyjue") && url != fileURL {
            guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                  modified < cutoff else { continue }
            do {
                try fileManager.removeItem(at: url)
                emit(Date(), .info, "app", "Deleted log older than \(Self.retentionDays) days: \(url.lastPathComponent)")
            } catch {
                mirror.error("Could not delete old log \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }

    private func readLines(at url: URL) -> [String] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }
}
