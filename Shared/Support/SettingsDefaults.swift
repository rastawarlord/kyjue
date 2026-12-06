import Foundation
import OSLog

/// Settings pages that have a Reset to Defaults action.
/// Pages that hold account or project data are not listed here, because reset must not touch those.
enum SettingsPage: String, CaseIterable, Identifiable {
    case board
    case appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .board: "Board"
        case .appearance: "Appearance"
        }
    }

    /// Shown under the button, so the user knows what will change before pressing it.
    var resetNote: String {
        switch self {
        case .board:
            "Resets Column width to \"\(BoardWidthStyle.fit.title)\". The board updates right away. You can undo this in the change history."
        case .appearance:
            "Resets the mode to Dark, all colors, the font shape, the Size slider, and turns on Start in dark mode on this Mac. Text sizes saved on your account are not changed. You can undo this in the change history."
        }
    }
}

/// Page-to-keys registry for Reset to Defaults. Defaults are not copied here as literals.
/// Each entry uses the same default the app reads: the @AppStorage default for the key, or the
/// store's own fallback when the saved value is missing.
enum SettingsDefaults {
    /// The value a key returns to when reset.
    enum Default: Equatable {
        /// Remove the saved value. The app then reads its built-in starting values.
        case absent
        /// Write this value. It is the same value the page's control starts from.
        case value(String)
    }

    struct KeyDefault: Equatable {
        let key: String
        let value: Default
    }

    static func keys(for page: SettingsPage) -> [KeyDefault] {
        switch page {
        case .board:
            [KeyDefault(key: KyjueSettingsKey.boardWidthStyle, value: .value(BoardWidthStyle.fit.rawValue))]
        case .appearance:
            [KeyDefault(key: KyjueSettingsKey.appearance, value: .absent)]
        }
    }
}

/// Runs Reset to Defaults for one page and records it as one undoable change.
@MainActor
enum SettingsReset {
    private static let log = Logger(subsystem: "org.kyjue", category: "settings")

    /// Captures the previous value of every key on the page, records one undoable entry, then applies the defaults.
    /// Throws if a previous value cannot be encoded. In that case nothing is recorded or changed.
    static func reset(_ page: SettingsPage, actor: String) throws {
        let entries = SettingsDefaults.keys(for: page)
        let defaults = UserDefaults.standard

        try recordThenChange("Reset \(page.title) settings to defaults", keys: entries.map(\.key), actor: actor) {
            for entry in entries {
                switch entry.value {
                case .absent:
                    defaults.removeObject(forKey: entry.key)
                case .value(let value):
                    defaults.set(value, forKey: entry.key)
                }
            }

            if page == .appearance {
                // The store keeps its choices in memory. Re-read them after the saved value was removed.
                // Text sizes stay as they are: they are saved on the account, which undo cannot restore.
                AppearanceStore.shared.reloadFromDefaults()
                AppearanceStore.shared.adoptUserTextSizes(AuthSession.shared.current?.textSizesJSON ?? "")
            }
        }
        log.info("Reset \(page.rawValue, privacy: .public) settings to defaults")
    }

    /// Records ONE undoable entry whose steps hold the previous value of each key, then runs `change`.
    /// Every previous value is captured before anything is recorded or changed. If one cannot be encoded, this throws
    /// and nothing changes. Use it for any change to a key in UserDefaults, so the change can be undone.
    static func recordThenChange(_ summary: String, keys: [String], actor: String, change: () -> Void) throws {
        let defaults = UserDefaults.standard
        let steps = try keys.map { key in
            UndoStep.userDefault(key: key, previous: try encodedPreviousValue(for: key, in: defaults))
        }
        ChangeHistory.shared.record(summary, actor: actor, steps: steps)
        change()
    }

    /// The stored value as a binary property list, or nil when the key is absent.
    /// Undo decodes it with PropertyListSerialization.propertyList(from:options:format:).
    private static func encodedPreviousValue(for key: String, in defaults: UserDefaults) throws -> Data? {
        guard let value = defaults.object(forKey: key) else { return nil }
        return try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }
}
