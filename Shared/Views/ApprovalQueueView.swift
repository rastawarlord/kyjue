import SwiftUI
import SwiftData

/// iPhone: Change Requests waiting for their named approver. One tap approves or rejects.
/// Only the named approver can decide; the other buttons are disabled with a reason.
struct ApprovalQueueView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    private var items: [WorkItem] { ApprovalQueueRules.pending(in: WorkItem.visible(project.items)) }
    @State private var pendingRejection: WorkItem?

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
                                    pendingRejection = item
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
        .alert("Reject \(pendingRejection?.itemKey ?? "this change")?", isPresented: Binding(
            get: { pendingRejection != nil },
            set: { if !$0 { pendingRejection = nil } }
        )) {
            Button("Reject", role: .destructive) {
                if let pendingRejection {
                    _ = WorkItemService.reject(pendingRejection, context: modelContext)
                }
                pendingRejection = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rejecting sets this approval to Rejected and moves the item back to In Progress. The change cannot be approved afterwards. This cannot be undone.")
        }
    }
}
