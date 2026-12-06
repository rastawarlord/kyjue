import SwiftUI

/// Settings → Board: how wide the Kanban columns are, with live examples to compare.
struct BoardSettingsView: View {
    @AppStorage(KyjueSettingsKey.boardWidthStyle) private var widthStyleRaw = BoardWidthStyle.fit.rawValue
    @State private var sampleWidth: Double = 1440
    @State private var resetError: String?

    private let columnNames = ["To Do", "Blocked", "In Progress", "Review", "Done"]
    private let exampleBoxWidth: CGFloat = 520

    private var selected: BoardWidthStyle {
        BoardWidthStyle(rawValue: widthStyleRaw) ?? .fit
    }

    var body: some View {
        Form {
            Section {
                Picker("Column width", selection: $widthStyleRaw) {
                    ForEach(BoardWidthStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.radioGroup)
                Text(selected.detail)
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Kanban board")
            } footer: {
                Text("This applies to the board right away. Your choice is saved on this Mac.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                LabeledContent("Board width") {
                    HStack {
                        Slider(value: $sampleWidth, in: 900...1800, step: 20)
                            .frame(width: 200)
                        Text("\(Int(sampleWidth)) pt")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
                ForEach(BoardWidthStyle.allCases) { style in
                    example(style)
                }
            } header: {
                Text("Examples")
            } footer: {
                Text("Each example shows five columns at the board width above. Columns that run past the edge scroll sideways. Drag the slider to see where each style starts to scroll.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Button("Reset to Defaults") { resetPage() }
                Text(SettingsPage.board.resetNote)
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

    private func resetPage() {
        do {
            try SettingsReset.reset(.board, actor: AuthSession.shared.current?.username ?? "Unknown")
            resetError = nil
        } catch {
            resetError = "Reset failed: \(error.localizedDescription)"
        }
    }

    private func example(_ style: BoardWidthStyle) -> some View {
        let available = CGFloat(sampleWidth)
        let width = BoardLayout.columnWidth(available: available, columnCount: columnNames.count, minWidth: style.minColumnWidth)
        let grid = BoardLayout.gridWidth(columnWidth: width, columnCount: columnNames.count)
        let fits = grid <= available + 0.5
        let scale = exampleBoxWidth / available

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(style.title)
                    .font(Appearance.base(.headline).bold())
                Spacer()
                Text("Column \(Int(width)) pt · \(fits ? "All 5 columns fit" : "Scrolls sideways")")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(fits ? Color.green : Color.orange)
            }
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: BoardLayout.laneTitleWidth * scale)
                ForEach(columnNames, id: \.self) { name in
                    Text(name)
                        .font(Appearance.base(.caption))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(width: width * scale - 4, height: 56)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Appearance.surface)
                        )
                        .padding(2)
                }
            }
            .frame(width: exampleBoxWidth, alignment: .leading)
            .clipped()
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.secondary.opacity(0.4))
            )
        }
        .padding(.vertical, 4)
    }
}
