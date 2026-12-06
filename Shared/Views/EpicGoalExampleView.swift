import SwiftUI

/// A complete example Epic goal, so people can see the level of detail a goal needs.
struct EpicGoalExampleView: View {
    @Environment(\.dismiss) private var dismiss

    private let example = """
    Outcome: Customers can pay by card or Apple Pay at checkout on web and iPhone.

    Success measures:
    - 95% of checkout attempts complete without an error.
    - Checkout takes under 3 seconds at the payment step.

    Scope: card and Apple Pay payments, web and iPhone checkout.
    Out of scope: refunds, subscriptions, and payment in other countries.

    Owner: Payments agent (AI agent).
    Target window: the two-week sprints in Q1.

    Depends on: KJU-12 (payment provider sandbox key), KJU-19 (order status API).
    Done when: the success measures hold for two full weeks after release.
    """

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("An Epic goal states the outcome, how you will measure it, what is in and out of scope, who owns it, and what it depends on.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(example)
                        .font(.body)
                        .textSelection(.enabled)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(20)
            }
            .navigationTitle("Example Epic goal")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
