import SwiftUI
import AppKit

/// Settings → Appearance: mode, colors (color wheel or RGB/hex), font shape, and font size.
struct AppearanceSettingsView: View {
    @Bindable private var store = AppearanceStore.shared

    @AppStorage(KyjueSettingsKey.homeActivityTitleSize) private var activitySizeText = "20"
    @AppStorage(KyjueSettingsKey.homeActivityTitleColor) private var activityColorHex = HomeTitleStyle.defaultColorHex

    var body: some View {
        Form {
            Section {
                LabeledContent("Recent Activity title size") {
                    HStack {
                        Slider(value: activitySize, in: 14...36, step: 1)
                            .frame(width: 180)
                        Text("\(Int(HomeTitleStyle.size(from: activitySizeText))) pt")
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                    }
                }
                ColorPicker("Recent Activity title color", selection: activityColor, supportsOpacity: false)
                Text("Recent Activity title on Home. Default: 20 pt, yellow.")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Home")
            }

            Section {
                Toggle("Start in dark mode", isOn: $store.startsInDarkMode)
            } header: {
                Text("Startup")
            } footer: {
                Text("When on, Kyjue opens in Dark mode. This is saved on this Mac, so it applies to every account that signs in here.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Picker("Mode", selection: $store.mode) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Light is a soft orange. Dark is blue. High Contrast is black and white with a yellow accent. Each mode keeps its own colors.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                ForEach(ColorRole.allCases) { role in
                    colorRow(role)
                }
                Button("Reset Colors for \(store.mode.title)") {
                    store.resetColors(for: store.mode)
                }
            } header: {
                Text("Colors for \(store.mode.title)")
            } footer: {
                Text("Use the color wheel, or type RGB values from 0 to 255, or a hex code such as #FF8800.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Picker("Shape", selection: $store.fontFamily) {
                    ForEach(FontFamily.allCases) { Text($0.title).tag($0) }
                }
                LabeledContent("Size") {
                    HStack {
                        Slider(value: $store.sizeScale, in: 0.8...1.4, step: 0.05)
                            .frame(width: 220)
                        Text("\(Int((store.sizeScale * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                    }
                }
                Text("Sample: Kanban Board, 3 items, Ship Kyjue v1.0 MVP")
                    .font(Appearance.base(.body))
            } header: {
                Text("Font")
            } footer: {
                Text("The shape and size apply to every menu and screen. The text color is set above under Text.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Button("Reset All Appearance Settings", role: .destructive) {
                    store.resetAll()
                }
            }
        }
        .formStyle(.grouped)
    }

    private func colorRow(_ role: ColorRole) -> some View {
        let color = store.palette(for: store.mode).color(for: role)
        return HStack(spacing: 10) {
            Text(role.title)
                .frame(width: 130, alignment: .leading)
            ColorPicker(role.title, selection: Binding(
                get: { color.color },
                set: { store.update(role, to: RGBColor(nsColor: $0), in: store.mode) }
            ), supportsOpacity: false)
            .labelsHidden()
            channelField("R", role, 0)
            channelField("G", role, 1)
            channelField("B", role, 2)
            HexField(value: color.hexString) { text in
                if let parsed = RGBColor(hexText: text) {
                    store.update(role, to: parsed, in: store.mode)
                }
            }
        }
    }

    private func channelField(_ label: String, _ role: ColorRole, _ index: Int) -> some View {
        TextField(label, value: Binding(
            get: { Int((store.palette(for: store.mode).color(for: role).component(index) * 255).rounded()) },
            set: { newValue in
                var color = store.palette(for: store.mode).color(for: role)
                color.setComponent(index, to: Double(min(max(newValue, 0), 255)) / 255)
                store.update(role, to: color, in: store.mode)
            }
        ), format: .number)
        .frame(width: 46)
        .textFieldStyle(.roundedBorder)
    }
}

/// Hex text field. Commits on Return or when focus leaves; an invalid value is not applied.
private struct HexField: View {
    let value: String
    let commit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("#RRGGBB", text: $draft)
            .frame(width: 88)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .onSubmit(save)
            .onChange(of: isFocused) { _, focused in
                if !focused { save() }
            }
            .onChange(of: value) { _, newValue in
                if !isFocused { draft = newValue }
            }
            .onAppear { draft = value }
    }

    private func save() {
        commit(draft)
        draft = value
    }
}

extension RGBColor {
    /// Converts a SwiftUI color from the color wheel into sRGB components.
    init(nsColor color: Color) {
        let converted = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(red: Double(converted.redComponent), green: Double(converted.greenComponent), blue: Double(converted.blueComponent))
    }
}

// MARK: - Home title bindings

extension AppearanceSettingsView {
    private var activitySize: Binding<Double> {
        Binding(
            get: { HomeTitleStyle.size(from: activitySizeText) },
            set: { activitySizeText = String(Int($0.rounded())) }
        )
    }

    private var activityColor: Binding<Color> {
        Binding(
            get: { HomeTitleStyle.color(from: activityColorHex) },
            set: { activityColorHex = RGBColor(nsColor: $0).hexString }
        )
    }
}

/// Home title style: stored as text, read back with a safe default.
enum HomeTitleStyle {
    static let defaultSize: Double = 20
    static let defaultColorHex = "#FFCC00"

    static func size(from text: String) -> Double {
        min(max(Double(text) ?? defaultSize, 14), 36)
    }

    static func color(from hex: String) -> Color {
        RGBColor(hexText: hex)?.color ?? RGBColor(hexText: defaultColorHex)?.color ?? .yellow
    }
}
