import SwiftUI
import SwiftData

/// iPhone: work that needs a person. Blocked items, and items waiting in Review for approval.
struct NeedsYouView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    private var items: [WorkItem] { AgentBoardRules.needsYou(project.items) }

    var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "Nothing needs you",
                    systemImage: "checkmark.seal",
                    description: Text("Blocked work and items waiting for review appear here.")
                )
            } else {
                List {
                    ForEach(items) { item in
                        NavigationLink {
                            WorkItemDetailView(item: item)
                        } label: {
                            NeedsYouRow(item: item)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("In Progress") {
                                _ = WorkItemService.changeStatus(of: item, to: .inProgress, context: modelContext)
                            }
                            .tint(.blue)
                        }
                        // Rows sit on the theme background, as on the Backlog.
                        .listRowBackground(Color.clear)
                    }
                }
            }
        }
        .groupedListStyle()
        .scrollContentBackground(.hidden)
        .background(Appearance.background.ignoresSafeArea())
        .preferredColorScheme(Appearance.colorScheme)
        .navigationTitle("Needs You")
        .toolbar {
            // The approval queue: Change Requests waiting for their approver.
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    ApprovalQueueView(project: project)
                } label: {
                    Label("Approvals \(ApprovalQueueRules.pending(in: project.items).count)", systemImage: "checkmark.seal")
                }
            }
        }
    }
}

private struct NeedsYouRow: View {
    let item: WorkItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.itemKey).font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Text(item.status.description)
                    .font(.caption.bold())
                    .foregroundStyle(item.status == .blocked ? Color.red : Color.orange)
            }
            if item.status == .blocked {
                let since = EscalationRules.blockedSince(item: item)
                let escalated = since.map { EscalationRules.isEscalated(since: $0) } ?? false
                Text(EscalationRules.label(since: since))
                    .font(.caption)
                    .foregroundStyle(escalated ? Color.red : Color.secondary)
            }
            Text(item.summary).font(.body).lineLimit(2)
            let name = item.assignee.trimmed
            Text(name.isEmpty ? "Unassigned" : name).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
