import Foundation

/// Home title style. The card title size is saved per account. Shared by macOS and iPad.
enum HomeTitleStyle {
    static let defaultSize: Double = 20
    /// Card titles may be between these sizes, in points.
    static let sizeRange: ClosedRange<Double> = 14...36

    static func clampedSize(_ value: Double) -> Double {
        min(max(value, sizeRange.lowerBound), sizeRange.upperBound)
    }
}
