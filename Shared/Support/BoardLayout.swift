import CoreGraphics

/// Pure layout rules for the Kanban board, kept separate from the view so they can be tested.
enum BoardLayout {
    static let laneTitleWidth: CGFloat = 220
    static let minColumnWidth: CGFloat = 260

    /// Columns share the width left after the swimlane title column. Never narrower than `minColumnWidth`;
    /// below that the board scrolls sideways instead of squeezing the cards.
    static func columnWidth(available: CGFloat, columnCount: Int) -> CGFloat {
        max(minColumnWidth, (available - laneTitleWidth) / CGFloat(max(columnCount, 1)))
    }

    /// Total width of the board grid for a given column width.
    static func gridWidth(columnWidth: CGFloat, columnCount: Int) -> CGFloat {
        laneTitleWidth + columnWidth * CGFloat(columnCount)
    }
}
