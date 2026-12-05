import SwiftUI
import Charts

/// Sprint burndown chart. Opened from the sprint strip for people only.
struct BurndownView: View {
    @Environment(\.dismiss) private var dismiss
    let sprint: Sprint

    var body: some View {
        let points = BurndownService.points(for: sprint)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Burndown: \(sprint.name)")
                    .font(.title3.bold())
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            if points.isEmpty {
                ContentUnavailableView("No estimates in this sprint", systemImage: "chart.line.downtrend.xyaxis",
                                       description: Text("Add hours to Task or Sub-task items in this sprint."))
            } else {
                Chart {
                    ForEach(points) { point in
                        LineMark(
                            x: .value("Day", point.day, unit: .day),
                            y: .value("Hours left", point.ideal)
                        )
                        .foregroundStyle(by: .value("Line", "Ideal"))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                    ForEach(points) { point in
                        if let actual = point.actual {
                            LineMark(
                                x: .value("Day", point.day, unit: .day),
                                y: .value("Hours left", actual)
                            )
                            .foregroundStyle(by: .value("Line", "Actual"))
                            .symbol(Circle())
                        }
                    }
                }
                .chartForegroundStyleScale(["Ideal": Color.secondary, "Actual": KyjuePalette.blue])
                .chartYAxisLabel("Hours left")
                .frame(minHeight: 300)
            }
        }
        .padding(24)
        .frame(minWidth: 560, minHeight: 420)
    }
}
