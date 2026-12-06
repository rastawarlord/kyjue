#if os(iOS)
import UIKit
#endif
import SwiftUI
import OSLog

enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case light, dark, highContrast

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "Light"
        case .dark: "Dark"
        case .highContrast: "High Contrast"
        }
    }
}

enum FontFamily: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, rounded, serif, monospaced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .monospaced: "Monospaced"
        }
    }

    var design: Font.Design {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

/// One color as sRGB components from 0 to 1.
struct RGBColor: Codable, Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// Channel 0 is red, 1 is green, 2 is blue. Values are 0 to 1.
    func component(_ index: Int) -> Double {
        [red, green, blue][index]
    }

    mutating func setComponent(_ index: Int, to value: Double) {
        let clamped = min(max(value, 0), 1)
        switch index {
        case 0: red = clamped
        case 1: green = clamped
        default: blue = clamped
        }
    }

    var hexString: String {
        String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    /// Parses "#RRGGBB" or "RRGGBB". Returns nil for anything else.
    init?(hexText: String) {
        var text = hexText.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(hex: value)
    }
}

/// The five colors that make up one mode.
struct ThemePalette: Codable, Equatable, Sendable {
    var background: RGBColor
    var surface: RGBColor
    var fill: RGBColor
    var text: RGBColor
    var accent: RGBColor

    func color(for role: ColorRole) -> RGBColor {
        switch role {
        case .background: background
        case .surface: surface
        case .fill: fill
        case .text: text
        case .accent: accent
        }
    }

    mutating func set(_ role: ColorRole, to color: RGBColor) {
        switch role {
        case .background: background = color
        case .surface: surface = color
        case .fill: fill = color
        case .text: text = color
        case .accent: accent = color
        }
    }
}

enum ColorRole: String, CaseIterable, Identifiable, Sendable {
    case background, surface, fill, text, accent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .background: "Background"
        case .surface: "Cards and panels"
        case .fill: "Pills and fills"
        case .text: "Text"
        case .accent: "Accent"
        }
    }
}

/// Holds the appearance choices. Saved to UserDefaults as one JSON value.
@MainActor
@Observable
final class AppearanceStore {
    static let shared = AppearanceStore()
    private static let defaultsKey = "kyjue.appearance"
    private static let log = Logger(subsystem: "org.kyjue", category: "appearance")

    /// The single source for the Light starting colors. Used by the default table and as the fallback.
    private static let lightPalette = ThemePalette(
        background: RGBColor(hex: 0xFFF7EE),
        surface: RGBColor(hex: 0xFFEBD8),
        fill: RGBColor(hex: 0xF8D5AE),
        text: RGBColor(hex: 0x3A220F),
        accent: RGBColor(hex: 0xD9702A)
    )

    /// Starting colors. Light is a very soft orange; Dark is blue; High Contrast is black and white with a yellow accent.
    static let defaultPalettes: [AppearanceMode: ThemePalette] = [
        .light: lightPalette,
        .dark: ThemePalette(
            background: RGBColor(hex: 0x0B1B33),
            surface: RGBColor(hex: 0x132B4D),
            fill: RGBColor(hex: 0x1E3D6B),
            text: RGBColor(hex: 0xE8F0FF),
            accent: RGBColor(hex: 0x4C8DFF)
        ),
        .highContrast: ThemePalette(
            background: RGBColor(hex: 0x000000),
            surface: RGBColor(hex: 0x111111),
            fill: RGBColor(hex: 0x262626),
            text: RGBColor(hex: 0xFFFFFF),
            accent: RGBColor(hex: 0xFFD60A)
        )
    ]

    var mode: AppearanceMode { didSet { save() } }
    /// When on, the app opens in Dark mode every time. This is set once per Mac, so it applies to every account.
    var startsInDarkMode: Bool { didSet { save() } }
    var fontFamily: FontFamily { didSet { save() } }
    /// Multiplier on every text size. 1.0 is the standard size.
    var sizeScale: Double { didSet { save() } }
    private var palettes: [AppearanceMode: ThemePalette] { didSet { save() } }
    /// Sizes the user changed, by role. A role missing from here uses its default size.
    /// Text sizes for the signed-in account. Each account keeps its own, saved on the account.
    private(set) var roleSizes: [FontRole: Double] = [:]

    func size(for role: FontRole) -> Double { roleSizes[role] ?? role.defaultSize }

    func setSize(_ role: FontRole, to points: Double) {
        roleSizes[role] = min(max(points, role.range.lowerBound), role.range.upperBound)
        persistRoleSizes()
    }

    func resetSize(for role: FontRole) throws {
        roleSizes[role] = nil
        persistRoleSizes()
        try saveAccountTextSizes()
    }

    /// Loads the sizes saved for an account when it signs in, or the defaults when it signs out.
    func adoptUserTextSizes(_ json: String) {
        roleSizes = Self.roleSizes(fromJSON: json)
    }

    private func persistRoleSizes() {
        AuthSession.shared.current?.textSizesJSON = Self.json(fromRoleSizes: roleSizes)
    }

    /// Saves the signed-in account's text sizes to the store, so a reset survives a relaunch.
    /// Logs and rethrows a failed save, so the screen can report it.
    private func saveAccountTextSizes() throws {
        guard let account = AuthSession.shared.current else { return }
        do {
            try account.modelContext?.save()
        } catch {
            Self.log.error("Saving the account's text sizes failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    private static func json(fromRoleSizes sizes: [FontRole: Double]) -> String {
        let raw = Dictionary(uniqueKeysWithValues: sizes.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONEncoder().encode(raw) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func roleSizes(fromJSON json: String) -> [FontRole: Double] {
        guard !json.isEmpty, let data = json.data(using: .utf8),
              let raw = try? JSONDecoder().decode([String: Double].self, from: data) else { return [:] }
        var result: [FontRole: Double] = [:]
        for (key, value) in raw {
            guard let role = FontRole(rawValue: key) else { continue }
            result[role] = min(max(value, role.range.lowerBound), role.range.upperBound)
        }
        return result
    }

    private struct Saved: Codable {
        var mode: AppearanceMode
        var fontFamily: FontFamily
        var sizeScale: Double
        var palettes: [String: ThemePalette]
        var startsInDarkMode: Bool?
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            let darkStart = saved.startsInDarkMode ?? true
            startsInDarkMode = darkStart
            mode = darkStart ? .dark : saved.mode
            fontFamily = saved.fontFamily
            sizeScale = min(max(saved.sizeScale, 0.8), 1.4)
            roleSizes = [:]
            var loaded = Self.defaultPalettes
            for (key, palette) in saved.palettes {
                if let mode = AppearanceMode(rawValue: key) { loaded[mode] = palette }
            }
            palettes = loaded
        } else {
            startsInDarkMode = true
            mode = .dark
            fontFamily = .system
            sizeScale = 1.0
            roleSizes = [:]
            palettes = Self.defaultPalettes
        }
    }

    /// Re-reads the saved choices, for example after a restore from backup.
    func reloadFromDefaults() {
        let saved = (UserDefaults.standard.data(forKey: Self.defaultsKey))
            .flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        let darkStart = saved?.startsInDarkMode ?? true
        startsInDarkMode = darkStart
        mode = darkStart ? .dark : (saved?.mode ?? .dark)
        fontFamily = saved?.fontFamily ?? .system
        sizeScale = min(max(saved?.sizeScale ?? 1.0, 0.8), 1.4)
        roleSizes = [:]
        var loaded = Self.defaultPalettes
        for (key, palette) in saved?.palettes ?? [:] {
            if let mode = AppearanceMode(rawValue: key) { loaded[mode] = palette }
        }
        palettes = loaded
    }

    func palette(for mode: AppearanceMode) -> ThemePalette {
        palettes[mode] ?? Self.defaultPalettes[mode] ?? Self.lightPalette
    }

    func update(_ role: ColorRole, to color: RGBColor, in mode: AppearanceMode) {
        var palette = palette(for: mode)
        palette.set(role, to: color)
        palettes[mode] = palette
    }

    func resetColors(for mode: AppearanceMode) {
        palettes[mode] = Self.defaultPalettes[mode]
    }

    func resetAll() throws {
        mode = .dark
        fontFamily = .system
        sizeScale = 1.0
        palettes = Self.defaultPalettes
        adoptUserTextSizes("")
        persistRoleSizes()
        try saveAccountTextSizes()
    }

    private func save() {
        let saved = Saved(
            mode: mode,
            fontFamily: fontFamily,
            sizeScale: sizeScale,
            palettes: Dictionary(uniqueKeysWithValues: palettes.map { ($0.key.rawValue, $0.value) }),
            startsInDarkMode: startsInDarkMode
        )
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(saved), forKey: Self.defaultsKey)
        } catch {
            Self.log.error("Could not save appearance: \(error.localizedDescription)")
        }
    }
}

extension View {
    /// Applies the chosen mode to a window: its color scheme, accent, text color, and page background.
    /// Lists, forms, and scroll views inside the window draw no gray panel of their own,
    /// so every menu sits on the same page background as the Backlog.
    @MainActor func themed() -> some View {
        self
            .preferredColorScheme(Appearance.colorScheme)
            .tint(Appearance.accent)
            .foregroundStyle(Appearance.text)
            .scrollContentBackground(.hidden)
            .background(Appearance.background.ignoresSafeArea())
            #if os(macOS)
            .toolbarBackground(Appearance.background, for: .windowToolbar)
            .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
            #endif
    }
}

/// Read-only access used by every view: colors and fonts for the current mode and settings.
@MainActor
enum Appearance {
    static var store: AppearanceStore { .shared }

    static var palette: ThemePalette {
        #if os(iOS)
        // iPhone light mode uses its own soft orange. Dark mode is the same blue as the Mac and iPad.
        if UIDevice.current.userInterfaceIdiom == .phone {
            if store.mode == .light { return iPhoneLightPalette }
        }
        #endif
        return store.palette(for: store.mode)
    }

    /// iPhone light mode: soft orange.
    static let iPhoneLightPalette = ThemePalette(
        background: RGBColor(hex: 0xFFF4E6),
        surface: RGBColor(hex: 0xFFE7CC),
        fill: RGBColor(hex: 0xF9D3A4),
        text: RGBColor(hex: 0x3A220F),
        accent: RGBColor(hex: 0xD9702A)
    )

    static var background: Color { palette.background.color }
    static var surface: Color { palette.surface.color }
    static var fill: Color { palette.fill.color }
    static var text: Color { palette.text.color }
    static var accent: Color { palette.accent.color }

    /// Light mode asks for the light system appearance; the other two use dark controls.
    static var colorScheme: ColorScheme { store.mode == .light ? .light : .dark }


    /// A text style at the chosen size, shape, and weight.
    static func base(_ style: Font.TextStyle) -> Font {
        let size = store.size(for: FontRole.forStyle(style)) * store.sizeScale
        return .system(size: CGFloat(size), design: store.fontFamily.design)
    }

    /// A fixed point size, scaled by the size factor.
    static func system(size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        .system(size: size * CGFloat(store.sizeScale), weight: weight, design: design ?? store.fontFamily.design)
    }
}

/// The text roles every page uses. Each role has one default size, and the user can change it in Settings → Appearance.
/// Changing a role changes that element on every page.
enum FontRole: String, CaseIterable, Identifiable {
    case title, heading, body, caption, small

    var id: String { rawValue }

    var label: String {
        switch self {
        case .title: "Page titles"
        case .heading: "Section headings"
        case .body: "Body text and cards"
        case .caption: "Labels and captions"
        case .small: "Small notes"
        }
    }

    var defaultSize: Double {
        switch self {
        case .title: 26
        case .heading: 17
        case .body: 14
        case .caption: 12
        case .small: 11
        }
    }

    /// The smallest and largest size a user can choose, in points.
    var range: ClosedRange<Double> { 9...40 }

    /// Maps a system text style to its role, so existing call sites keep working.
    static func forStyle(_ style: Font.TextStyle) -> FontRole {
        switch style {
        case .largeTitle, .title: .title
        case .title2, .title3, .headline: .heading
        case .body, .callout, .subheadline: .body
        case .caption: .caption
        default: .small
        }
    }
}
