import Foundation

/// The app's saved preferences, as a value that can be written into a backup and read back.
/// Session state (who is signed in) is left out on purpose.
struct SettingsBackup: Codable, Equatable, Sendable {
    var strings: [String: String] = [:]
    var flags: [String: Bool] = [:]
    /// The appearance choices, stored by the appearance store as one JSON value.
    var appearance: Data?
}

/// Which UserDefaults keys belong to the app's settings, and how to copy them in and out.
enum AppSettingsBackup {
    /// Text and number settings: board width, swimlanes, timeline scale, board title, selected project.
    static let stringKeys: [String] = [
        KyjueSettingsKey.boardWidthStyle,
        KyjueSettingsKey.swimlaneGrouping,
        KyjueSettingsKey.timelineScale,
        KyjueSettingsKey.boardTitle,
        KyjueSettingsKey.selectedProjectID,
        KyjueSettingsKey.lastUsername
    ]

    /// On/off settings.
    static let flagKeys: [String] = [
        KyjueSettingsKey.rememberMe
    ]

    static let appearanceKey = KyjueSettingsKey.appearance

    /// Copies the current preferences. Keys that were never set are left out.
    static func capture(from defaults: UserDefaults = .standard) -> SettingsBackup {
        var backup = SettingsBackup()
        for key in stringKeys {
            if let value = defaults.string(forKey: key) { backup.strings[key] = value }
        }
        for key in flagKeys {
            if let value = defaults.object(forKey: key) as? Bool { backup.flags[key] = value }
        }
        backup.appearance = defaults.data(forKey: appearanceKey)
        return backup
    }

    /// Writes saved preferences back. Only keys present in the backup are changed.
    /// `remapProjectID` turns a project ID from the backup into the ID of the project it became on this Mac.
    static func restore(
        _ backup: SettingsBackup,
        into defaults: UserDefaults = .standard,
        remapProjectID: (String) -> String? = { $0 }
    ) {
        for key in stringKeys {
            guard var value = backup.strings[key] else { continue }
            if key == KyjueSettingsKey.selectedProjectID {
                value = remapProjectID(value) ?? ""
            }
            defaults.set(value, forKey: key)
        }
        for key in flagKeys {
            if let value = backup.flags[key] { defaults.set(value, forKey: key) }
        }
        if let appearance = backup.appearance {
            defaults.set(appearance, forKey: appearanceKey)
        }
    }

    /// The keys that `restore` will overwrite for this backup, in the order it writes them.
    /// Keys missing from the backup are not listed, because restore leaves them alone.
    static func keysWritten(by backup: SettingsBackup) -> [String] {
        var keys = stringKeys.filter { backup.strings[$0] != nil }
        keys += flagKeys.filter { backup.flags[$0] != nil }
        if backup.appearance != nil { keys.append(appearanceKey) }
        return keys
    }

    /// One undo step per key that `restore` will overwrite, holding the value saved right now.
    /// Values are encoded as the undo contract requires (binary property list). Throws before anything is written.
    static func undoSteps(for backup: SettingsBackup, in defaults: UserDefaults = .standard) throws -> [UndoStep] {
        try keysWritten(by: backup).map { key in
            UndoStep.userDefault(key: key, previous: try encodedPreviousValue(for: key, in: defaults))
        }
    }

    /// The stored value as a binary property list, or nil when the key is absent.
    private static func encodedPreviousValue(for key: String, in defaults: UserDefaults) throws -> Data? {
        guard let value = defaults.object(forKey: key) else { return nil }
        return try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }
}
