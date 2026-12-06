import SwiftData
import SwiftUI

/// Lists recent changes, newest first. Undoable changes that have not been undone get an Undo button.
struct ChangeHistoryView: View {
    @Environment(\.modelContext) private var modelContext
    private let history = ChangeHistory.shared
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if history.entries.isEmpty {
                Text("No changes yet")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("No changes yet")
            } else {
                List(history.entries) { entry in
                    row(for: entry)
                }
            }
        }
        .navigationTitle("Change History")
        .alert("Could not undo", isPresented: isShowingError) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func row(for entry: ChangeEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.summary)
                    .font(.body)
                Text("\(entry.actor), \(entry.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            status(for: entry)
        }
    }

    @ViewBuilder
    private func status(for entry: ChangeEntry) -> some View {
        switch (entry.kind, entry.undone) {
        case (.undoable, false):
            Button("Undo") {
                undo(entry)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Undo: \(entry.summary)")
            .accessibilityHint("Reverts this change")
        case (.undoable, true):
            Text("Undone")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Undone")
        case (.permanent, _):
            Text("Cannot be undone")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Cannot be undone")
        }
    }

    private func undo(_ entry: ChangeEntry) {
        do {
            try history.undo(entry, projectContext: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var isShowingError: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}
