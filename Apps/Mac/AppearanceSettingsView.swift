import SwiftUI
import AppKit

/// Settings → Appearance: mode, colors (color wheel or RGB/hex), font shape, and font size.
struct AppearanceSettingsView: View {
    @Bindable private var store = AppearanceStore.shared
    @State private var resetError: String?
    @State private var colorsError: String?
    @State private var resetAllError: String?
    /// Error shown under the "Default" button of each text size row.
    @State private var textSizeErrors: [FontRole: String] = [:]

    var body: some View {
        Form {
            Section {
                ForEach(FontRole.allCases) { role in
                    LabeledContent(role.label) {
                        VStack(alignment: .trailing, spacing: 2) {
                            HStack {
                                Slider(value: roleBinding(role), in: role.range, step: 1)
                                    .frame(width: 180)
                                Text("\(Int(store.size(for: role))) pt")
                                    .monospacedDigit()
                                    .frame(width: 48, alignment: .trailing)
                                Button("Default") { resetTextSize(role) }
                                    .buttonStyle(.link)
                                    .disabled(store.roleSizes[role] == nil)
                            }
                            if let message = textSizeErrors[role] {
                                Text(message)
                                    .font(Appearance.base(.caption))
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }
                Text("Each page element starts at its default size. A change here applies on every page.")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                Text("A Default change can be undone from Change History, while the same account is signed in.")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Text sizes")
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
                Button("Reset Colors for \(store.mode.title)") { resetColors() }
                Text("Sets the \(store.mode.title) colors back to their starting values. The other modes keep their colors. You can undo this in the change history.")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let colorsError {
                    Text(colorsError)
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.red)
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
                Button("Reset All Appearance Settings", role: .destructive) { resetEverything() }
                Text("Sets the mode to Dark, and resets all colors, the font shape, the Size slider, and the text sizes saved on your account to their starting values. Start in dark mode is not changed. You can undo this in the change history, while the same account is signed in.")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let resetAllError {
                    Text(resetAllError)
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button("Reset to Defaults") { resetPage() }
                Text(SettingsPage.appearance.resetNote)
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let resetError {
                    Text(resetError)
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var actor: String { AuthSession.shared.current?.username ?? "Unknown" }

    /// Records one undoable entry with the account's saved text sizes, then resets one text size to its default.
    /// Nothing changes when no account is signed in.
    private func resetTextSize(_ role: FontRole) {
        guard let user = AuthSession.shared.current else {
            textSizeErrors[role] = "Sign in to change text sizes. Nothing was changed."
            return
        }
        // Read the saved sizes before anything changes, so undo can restore them.
        let previous = user.textSizesJSON
        ChangeHistory.shared.record(
            "Reset \(role.label) text size to default",
            actor: user.username,
            steps: [.accountTextSizes(username: user.username, previous: previous)]
        )
        do {
            try store.resetSize(for: role)
            textSizeErrors[role] = nil
        } catch {
            textSizeErrors[role] = "Could not save the text size: \(error.localizedDescription). The size may return after a restart. The change is in Change History and can be undone."
        }
    }

    private func resetPage() {
        do {
            try SettingsReset.reset(.appearance, actor: actor)
            resetError = nil
        } catch {
            resetError = "Reset failed: \(error.localizedDescription)"
        }
    }

    /// Records one undoable entry for the saved appearance, then resets the colors for the current mode.
    private func resetColors() {
        let mode = store.mode
        do {
            try SettingsReset.recordThenChange("Reset \(mode.title) colors to defaults", keys: [KyjueSettingsKey.appearance], actor: actor) {
                store.resetColors(for: mode)
            }
            colorsError = nil
        } catch {
            colorsError = "Reset failed: \(error.localizedDescription)"
        }
    }

    /// Records ONE undoable entry holding the saved appearance and the signed-in account's text sizes,
    /// then resets every appearance setting. Nothing changes when no account is signed in.
    private func resetEverything() {
        guard let user = AuthSession.shared.current else {
            resetAllError = "Sign in to reset appearance settings. Nothing was changed."
            return
        }
        do {
            // Read the saved values before anything changes, so undo can restore them.
            let appearanceKey = KyjueSettingsKey.appearance
            let previousAppearance: Data? = try UserDefaults.standard.object(forKey: appearanceKey).map { value in
                try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
            }
            let previousTextSizes = user.textSizesJSON
            ChangeHistory.shared.record(
                "Reset all appearance settings to defaults",
                actor: user.username,
                steps: [
                    .userDefault(key: appearanceKey, previous: previousAppearance),
                    .accountTextSizes(username: user.username, previous: previousTextSizes)
                ]
            )
            try store.resetAll()
            resetAllError = nil
        } catch {
            resetAllError = "Reset failed: \(error.localizedDescription)"
        }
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

extension AppearanceSettingsView {
    private func roleBinding(_ role: FontRole) -> Binding<Double> {
        Binding(
            get: { store.size(for: role) },
            set: { store.setSize(role, to: $0.rounded()) }
        )
    }
}
