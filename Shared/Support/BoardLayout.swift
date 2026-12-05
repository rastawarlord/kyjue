import CoreGraphics

/// How narrow the Kanban columns may get before the board scrolls sideways.
enum BoardWidthStyle: String, CaseIterable, Identifiable, Sendable {
    case fit, comfortable, wide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fit: "Fit more columns"
        case .comfortable: "Comfortable"
        case .wide: "Wide"
        }
    }

    var detail: String {
        switch self {
        case .fit: "Narrowest columns. Five columns fit on most laptop screens."
        case .comfortable: "Balanced columns. Five columns need a wider window."
        case .wide: "Widest columns. The board scrolls sideways sooner."
        }
    }

    /// Smallest column width this style allows, in points.
    var minColumnWidth: CGFloat {
        switch self {
        case .fit: 200
        case .comfortable: 260
        case .wide: 340
        }
    }
}

/// Pure layout rules for the Kanban board, kept separate from the view so they can be tested.
enum BoardLayout {
    static let laneTitleWidth: CGFloat = 220
    static let minColumnWidth: CGFloat = BoardWidthStyle.fit.minColumnWidth

    /// Columns share the width left after the swimlane title column. Never narrower than `minWidth`;
    /// below that the board scrolls sideways instead of squeezing the cards.
    static func columnWidth(available: CGFloat, columnCount: Int, minWidth: CGFloat = minColumnWidth) -> CGFloat {
        max(minWidth, (available - laneTitleWidth) / CGFloat(max(columnCount, 1)))
    }

    /// Total width of the board grid for a given column width.
    static func gridWidth(columnWidth: CGFloat, columnCount: Int) -> CGFloat {
        laneTitleWidth + columnWidth * CGFloat(columnCount)
    }
}
