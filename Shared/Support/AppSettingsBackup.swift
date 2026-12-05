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
        KyjueSettingsKey.lastUsername,
        KyjueSettingsKey.homeActivityTitleSize,
        KyjueSettingsKey.homeActivityTitleColor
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
}
