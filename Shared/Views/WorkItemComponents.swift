import SwiftUI
#if os(iOS)
import UIKit
#endif

struct PriorityBadge: View {
    let priority: WorkItemPriority

    var body: some View {
        Label(priority.description, systemImage: "arrow.up")
            .font(Appearance.base(.caption2).weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(priority.tint)
    }
}

struct StatusBadge: View {
    let status: WorkItemStatus

    var body: some View {
        Text(status.description)
            .font(Appearance.base(.caption2).weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(status.tint.opacity(0.18)))
            .foregroundStyle(status.tint)
    }
}

/// Column widths shared by the Backlog column labels and every row, so they line up.
enum BacklogColumn {
    static let spacing: CGFloat = 10
    static let icon: CGFloat = 20
    static let key: CGFloat = 84
    static let status: CGFloat = 110
    static let priority: CGFloat = 100
    static let sprint: CGFloat = 120
    static let assignee: CGFloat = 130
}

/// Labels above the Backlog rows. Same columns as `WorkItemRow`.
struct BacklogColumnHeader: View {
    var body: some View {
        HStack(spacing: BacklogColumn.spacing) {
            Color.clear.frame(width: BacklogColumn.icon)
            Text("Key").frame(width: BacklogColumn.key, alignment: .leading)
            Text("Summary").frame(maxWidth: .infinity, alignment: .leading)
            Text("Status").frame(width: BacklogColumn.status, alignment: .leading)
            Text("Priority").frame(width: BacklogColumn.priority, alignment: .leading)
            Text("Sprint").frame(width: BacklogColumn.sprint, alignment: .leading)
            Text("Assignee").frame(width: BacklogColumn.assignee, alignment: .leading)
        }
        .font(Appearance.base(.caption).weight(.semibold))
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}

/// One line per work item: type, key, summary, status, priority, sprint, assignee.
/// Single lines let a long backlog fit on screen; the summary is the only column that shrinks.
struct WorkItemRow: View {
    let item: WorkItem

    /// OBE and Canceled rows are muted and dashed, matching the Kanban card.
    private var isClosed: Bool { item.status == .obe || item.status == .canceled }

    private var assigneeText: String {
        let name = item.assignee.trimmed
        return name.isEmpty ? "Unassigned" : name
    }

    var body: some View {
        HStack(spacing: BacklogColumn.spacing) {
            Image(systemName: item.type.symbolName)
                .foregroundStyle(.secondary)
                .frame(width: BacklogColumn.icon)
                .accessibilityLabel(item.type.description)
            Text(item.itemKey)
                .font(Appearance.base(.caption).monospaced())
                .foregroundStyle(.secondary)
                .frame(width: BacklogColumn.key, alignment: .leading)
            Text(item.summary)
                .font(Appearance.base(.body))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            StatusBadge(status: item.status)
                .frame(width: BacklogColumn.status, alignment: .leading)
            PriorityBadge(priority: item.priority)
                .frame(width: BacklogColumn.priority, alignment: .leading)
            Text(item.sprint?.name ?? "Backlog")
                .font(Appearance.base(.caption))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: BacklogColumn.sprint, alignment: .leading)
            Text(assigneeText)
                .font(Appearance.base(.caption))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: BacklogColumn.assignee, alignment: .leading)
        }
        .padding(.vertical, 3)
        .opacity(isClosed ? 0.6 : 1)
        .overlay {
            if isClosed {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(KyjuePalette.slate, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
        }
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
    /// Card keys are brighter on the iPhone dark theme, where the system gray is hard to read.
    static var keyColor: Color {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone ? Appearance.text.opacity(0.85) : .secondary
        #else
        .secondary
        #endif
    }

    let item: WorkItem

    private var initials: String {
        let parts = item.assignee.trimmed.split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first }
        return letters.isEmpty ? "–" : String(letters).uppercased()
    }

    /// OBE and Canceled cards look different (muted fill, dashed border, status tag) so they are never read as open work.
    private var isClosed: Bool { item.status == .obe || item.status == .canceled }

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(item.priority.tint)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: item.type.symbolName)
                        .foregroundStyle(.secondary)
                    Text(item.itemKey)
                        .font(Appearance.base(.caption).monospaced())
                        .foregroundStyle(Self.keyColor)
                    Spacer()
                    if item.acceptanceCriteria.trimmed.isEmpty {
                        // "AC" marks a card with no acceptance criteria. The tooltip explains it.
                        Text("AC")
                            .font(Appearance.base(.caption2).bold())
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.18)))
                            .help("AC: acceptance criteria are missing. Open the ticket and add them.")
                            .accessibilityLabel("Acceptance criteria missing")
                            .accessibilityHint("AC means acceptance criteria. Open the ticket to add them.")
                    }
                    if isClosed {
                        Text(item.status.description)
                            .font(Appearance.base(.caption2).bold())
                            .foregroundStyle(KyjuePalette.slate)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(Capsule().strokeBorder(KyjuePalette.slate, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                            .accessibilityLabel("Status: \(item.status.description)")
                    }
                    if item.status == .done {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(KyjuePalette.green)
                    }
                }
                .font(Appearance.base(.caption))

                Text(item.summary)
                    .font(Appearance.base(.subheadline))
                    .foregroundStyle((item.status == .done || isClosed) ? Appearance.text.opacity(0.6) : Appearance.text)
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
        .opacity(isClosed ? 0.7 : 1)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isClosed ? Color.appCardBackground.opacity(0.45) : Color.appCardBackground)
                .shadow(color: .black.opacity(isClosed ? 0 : 0.08), radius: 3, y: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            if isClosed {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(KyjuePalette.slate, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
            }
        }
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

    /// Renders inline Markdown. Only web links stay clickable: file, custom, and other schemes show as plain text.
    static func render(_ source: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var rendered = (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
        let snapshot = rendered
        for run in snapshot.runs {
            guard let url = run.link else { continue }
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme != "http" && scheme != "https" {
                rendered[run.range].link = nil
            }
        }
        return rendered
    }
}

/// Text field that only writes back when the user submits or leaves the field.
struct CommittedTextField: View {
    let title: String
    let value: String
    var axis: Axis = .horizontal
    var allowEmpty = false
    /// Long text: edits over the word limit are refused, and a counter shows the count.
    var wordLimited = false
    let onCommit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField(title, text: $draft, axis: axis)
                .focused($isFocused)
                .onSubmit(commit)
                .onChange(of: isFocused) { _, focused in
                    if !focused { commit() }
                }
                .onChange(of: draft) { old, new in
                    if wordLimited && !WorkItemRules.fitsLongText(new) { draft = old }
                }
                .onChange(of: value) { _, newValue in
                    if !isFocused { draft = newValue }
                }
                .onAppear { draft = value }
            if wordLimited {
                Text("\(WorkItemRules.wordCount(draft)) of \(WorkItemRules.longTextWordLimit) words")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func commit() {
        let cleaned = wordLimited ? WorkItemRules.cleanLongText(draft) : draft
        let text = cleaned.trimmed
        if text == value { return }
        if wordLimited && !WorkItemRules.fitsLongText(text) {
            draft = value
            return
        }
        guard allowEmpty || !text.isEmpty else {
            draft = value
            return
        }
        onCommit(text)
    }
}
