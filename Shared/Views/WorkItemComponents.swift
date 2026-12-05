import SwiftUI

struct PriorityBadge: View {
    let priority: WorkItemPriority

    var body: some View {
        Label(priority.description, systemImage: "arrow.up")
            .font(Appearance.base(.caption2).weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(color)
    }

    private var color: Color {
        switch priority {
        case .highest: .red
        case .high: .orange
        case .medium: .yellow
        case .low: .blue
        case .lowest: .gray
        }
    }
}

struct StatusBadge: View {
    let status: WorkItemStatus

    var body: some View {
        Text(status.description)
            .font(Appearance.base(.caption2).weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }

    private var color: Color {
        switch status {
        case .todo: .gray
        case .blocked: .red
        case .inProgress: .blue
        case .review: KyjuePalette.violet
        case .done: .green
        }
    }
}

struct WorkItemRow: View {
    let item: WorkItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.type.symbolName)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.itemKey)
                    .font(Appearance.base(.caption).monospaced())
                    .foregroundStyle(.secondary)
                Text(item.summary)
                    .font(Appearance.base(.body))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    StatusBadge(status: item.status)
                    PriorityBadge(priority: item.priority)
                    if !item.labels.isEmpty {
                        Text(item.labels.joined(separator: ", "))
                            .font(Appearance.base(.caption2))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct ChildProgressBar: View {
    let done: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ProgressView(value: Double(done), total: Double(max(total, 1)))
            Text("\(done) of \(total) done")
                .font(Appearance.base(.caption))
                .foregroundStyle(.secondary)
        }
    }
}

/// Card used on the Kanban board and as the drag preview.
struct BoardCard: View {
    let item: WorkItem

    private var priorityColor: Color {
        switch item.priority {
        case .highest: KyjuePalette.red
        case .high: KyjuePalette.orange
        case .medium: KyjuePalette.amber
        case .low: KyjuePalette.cyan
        case .lowest: KyjuePalette.slate
        }
    }

    private var initials: String {
        let parts = item.assignee.trimmed.split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first }
        return letters.isEmpty ? "–" : String(letters).uppercased()
    }

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(priorityColor)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: item.type.symbolName)
                        .foregroundStyle(.secondary)
                    Text(item.itemKey)
                        .font(Appearance.base(.caption).monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    if item.status == .done {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(KyjuePalette.green)
                    }
                }
                .font(Appearance.base(.caption))

                Text(item.summary)
                    .font(Appearance.base(.subheadline))
                    .foregroundStyle(item.status == .done ? .secondary : .primary)
                    .strikethrough(item.status == .done)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)

                HStack(alignment: .bottom) {
                    if item.childProgress.total > 0 {
                        ChildProgressBar(done: item.childProgress.done, total: item.childProgress.total)
                    }
                    Spacer(minLength: 8)
                    Text(initials)
                        .font(Appearance.base(.caption2).bold())
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(KyjuePalette.violet.gradient))
                        .opacity(item.assignee.trimmed.isEmpty ? 0.35 : 1)
                }
            }
            .padding(10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.appCardBackground)
                .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct MarkdownText: View {
    let source: String

    var body: some View {
        if source.trimmed.isEmpty {
            Text("No description")
                .foregroundStyle(.secondary)
        } else {
            Text(Self.render(source))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func render(_ source: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
    }
}

/// Text field that only writes back when the user submits or leaves the field.
struct CommittedTextField: View {
    let title: String
    let value: String
    var axis: Axis = .horizontal
    var allowEmpty = false
    let onCommit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(title, text: $draft, axis: axis)
            .focused($isFocused)
            .onSubmit(commit)
            .onChange(of: isFocused) { _, focused in
                if !focused { commit() }
            }
            .onChange(of: value) { _, newValue in
                if !isFocused { draft = newValue }
            }
            .onAppear { draft = value }
    }

    private func commit() {
        let text = draft.trimmed
        if text == value { return }
        guard allowEmpty || !text.isEmpty else {
            draft = value
            return
        }
        onCommit(text)
    }
}
