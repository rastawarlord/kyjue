import Foundation
import SwiftData
import OSLog

/// Administrator tools: backups, CSV dumps, activity logs, and crash-report bundles.
/// Files are written under ~/Documents/kyjue-admin/. Password hashes and salts are never written out.
@MainActor
enum AdminService {
    private static let log = Logger(subsystem: "org.kyjue", category: "admin")

    /// Every admin action checks the signed-in role itself. The window's check is only the first layer.
    static func requireAdministrator() throws {
        guard AuthSession.shared.current?.role == .administrator else { throw AdminError.notAdministrator }
    }

    enum Folder: String, CaseIterable {
        case backups, dumps, logs, crashReports = "crash-reports"
    }

    /// Tests point this at a temporary folder so they never write to the real admin folder.
    static var rootOverride: URL?

    static var root: URL {
        if let rootOverride { return rootOverride }
        return userHome.appending(path: "Documents/kyjue-admin", directoryHint: .isDirectory)
    }

    /// The folder the admin tools write under: the home folder on macOS, the app's own container on iOS.
    static var userHome: URL {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser
        #else
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.deletingLastPathComponent()
            ?? FileManager.default.temporaryDirectory
        #endif
    }

    static func folderURL(_ folder: Folder) throws -> URL {
        let url = root.appending(path: folder.rawValue, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Newest first, for the file lists in the admin panel.
    static func files(in folder: Folder) -> [URL] {
        guard let url = try? folderURL(folder),
              let entries = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return [] }
        return entries.sorted { modified($0) > modified($1) }
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    /// Filename-safe timestamp, for example 2026-12-05-013045.
    static func stamp(_ date: Date = .now) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(
            format: "%04d-%02d-%02d-%02d%02d%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
            parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
        )
    }

    // MARK: - Project changes

    static func rename(_ project: Project, to name: String) throws {
        try requireAdministrator()
        let value = name.trimmed
        guard !value.isEmpty else { return }
        project.name = value
    }

    static func setDescription(_ project: Project, to text: String) throws {
        try requireAdministrator()
        project.projectDescription = text
    }

    /// Deletes the project and every work item, sprint, and program increment in it.
    static func delete(_ project: Project, context: ModelContext) throws {
        try requireAdministrator()
        let name = project.name
        context.delete(project)
        try context.save()
        log.info("Project deleted: \(name, privacy: .public)")
    }

    // MARK: - CSV dump

    static func dumpItemsCSV(_ project: Project, now: Date = .now) throws -> URL {
        try requireAdministrator()
        let header = ["Key", "Type", "Summary", "Status", "Priority", "Resolution", "Assignee", "Reporter",
                      "Sprint", "Parent", "Labels", "Story Points", "Hours", "Severity", "Approver", "Approved By",
                      "Created", "Updated"]
        let iso = Date.ISO8601FormatStyle()
        var lines = [header.map(csvField).joined(separator: ",")]
        for item in project.items.sorted(by: { $0.numericId < $1.numericId }) {
            let row: [String] = [
                item.itemKey, item.type.description, item.summary, item.status.description,
                item.priority.description, item.resolution.description, item.assignee, item.reporter,
                item.sprint?.name ?? "", item.parent?.itemKey ?? "", item.labels.joined(separator: "; "),
                item.storyPoints.map { String($0) } ?? "", item.hoursEstimate.map { String($0) } ?? "",
                item.severity?.description ?? "", item.approver, item.approvedBy,
                item.createdAt.formatted(iso), item.updatedAt.formatted(iso)
            ]
            lines.append(row.map(csvField).joined(separator: ","))
        }
        let url = try folderURL(.dumps).appending(path: "\(project.key)-items-\(stamp(now)).csv")
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Quotes a field when needed and doubles any inner quote marks (RFC 4180).
    static func csvField(_ value: String) -> String {
        let safe = neutralize(value)
        guard safe.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return safe }
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Spreadsheets run a cell that starts with = + - @ (or a tab or carriage return) as a formula.
    /// An apostrophe in front makes it plain text. Item text comes from any signed-in user, so this matters.
    static func neutralize(_ value: String) -> String {
        guard let first = value.first, "=+-@\t\r".contains(first) else { return value }
        return "'" + value
    }

    // MARK: - Activity log

    static func exportActivityLog(_ project: Project, now: Date = .now) throws -> URL {
        try requireAdministrator()
        let iso = Date.ISO8601FormatStyle()
        var lines = ["timestamp\tauthor\titem\tfield\told\tnew"]
        let entries = project.items.flatMap { item in
            item.activityLogs.map { (item, $0) }
        }.sorted { $0.1.timestamp < $1.1.timestamp }
        for (item, entry) in entries {
            lines.append([
                entry.timestamp.formatted(iso), entry.author, item.itemKey,
                entry.field, entry.oldValue, entry.newValue
            ].map { neutralize($0.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")) }
                .joined(separator: "\t"))
        }
        let url = try folderURL(.logs).appending(path: "\(project.key)-activity-\(stamp(now)).tsv")
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: - Crash reports

    /// Crash files for this app in the system diagnostics folder, newest first.
    static func systemCrashReports() -> [URL] {
        #if os(iOS)
        // iOS does not expose the system diagnostics folder to apps.
        return []
        #else
        let diagnostics = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Logs/DiagnosticReports", directoryHint: .isDirectory)
        guard let entries = try? FileManager.default.contentsOfDirectory(at: diagnostics, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return []
        }
        return entries
            .filter { $0.lastPathComponent.lowercased().hasPrefix("kyjue") }
            .sorted { modified($0) > modified($1) }
        #endif
    }

    /// A GitHub "new issue" link with the app version filled in. It opens in the browser and nothing is posted until you submit.
    static func crashIssueURL(bundleName: String?) -> URL? {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let body = """
        Crash report from Kyjue \(version) (build \(build)) on \(os).

        Describe what you were doing when it crashed:

        Attach the reviewed crash bundle folder\(bundleName.map { " (\($0))" } ?? "") from ~/Documents/kyjue-admin/crash-reports. Paths in it are redacted.
        """
        var components = URLComponents(string: "https://github.com/rastawarlord/kyjue/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: "Crash report: Kyjue \(version) (\(build))"),
            URLQueryItem(name: "body", value: body)
        ]
        return components?.url
    }

    /// Copies crash files into a new bundle with the home folder path replaced by "~", plus a summary.
    /// Nothing is sent anywhere.
    static func makeCrashBundle(now: Date = .now) throws -> URL {
        try requireAdministrator()
        let bundle = try folderURL(.crashReports).appending(path: "crash-\(stamp(now))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        let home = userHome.path
        let reports = systemCrashReports()
        var copied: [String] = []
        for report in reports {
            guard let text = try? String(contentsOf: report, encoding: .utf8) else { continue }
            let redacted = text.replacingOccurrences(of: home, with: "~")
            try redacted.write(to: bundle.appending(path: report.lastPathComponent), atomically: true, encoding: .utf8)
            copied.append(report.lastPathComponent)
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var summary = """
        # Kyjue crash report bundle

        - Created: \(now.formatted(.iso8601))
        - App version: \(version) (build \(build))
        - macOS: \(os)
        - Crash files found: \(reports.count)
        - Crash files copied: \(copied.count)

        Paths are redacted: the home folder appears as "~".
        Nothing has been sent. Review this folder before you share it.

        """
        for name in copied { summary += "- \(name)\n" }
        try summary.write(to: bundle.appending(path: "README.md"), atomically: true, encoding: .utf8)
        log.info("Crash bundle written with \(copied.count) files")
        return bundle
    }
}
