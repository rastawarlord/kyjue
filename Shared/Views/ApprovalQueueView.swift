import SwiftUI
import SwiftData

/// iPhone: Change Requests waiting for their named approver. One tap approves or rejects.
/// Only the named approver can decide; the other buttons are disabled with a reason.
struct ApprovalQueueView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    private var items: [WorkItem] { ApprovalQueueRules.pending(in: project.items) }

    var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "No approvals waiting",
                    systemImage: "checkmark.seal",
                    description: Text("Change Requests with an approver appear here until they are decided.")
                )
            } else {
                List {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.itemKey).font(.caption.monospaced()).foregroundStyle(.secondary)
                            Text(item.summary).font(.body).lineLimit(2)
                            Text("Approver: \(item.approver)").font(.caption).foregroundStyle(.secondary)
                            HStack {
                                Button("Approve") {
                                    _ = WorkItemService.approve(item, context: modelContext)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                Button("Reject", role: .destructive) {
                                    _ = WorkItemService.reject(item, context: modelContext)
                                }
                                .buttonStyle(.bordered)
                            }
                            .disabled(!WorkItemService.canApprove(item))
                            if !WorkItemService.canApprove(item) {
                                Text("Only \(item.approver) can decide this.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(Color.clear)
                    }
                }
            }
        }
        .groupedListStyle()
        .scrollContentBackground(.hidden)
        .background(Appearance.background.ignoresSafeArea())
        .preferredColorScheme(Appearance.colorScheme)
        .navigationTitle("Approvals")
    }
}
