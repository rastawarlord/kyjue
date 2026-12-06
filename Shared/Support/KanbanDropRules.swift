import CoreGraphics

/// Pure rules for dropping a Kanban card: which slot the pointer is in, and where the card sorts.
/// Kept free of SwiftUI so they can be tested directly.
enum KanbanDropRules {
    /// The slot index for a pointer: the number of cards whose vertical middle sits above the pointer.
    static func slotIndex(cardMidYs: [CGFloat], pointY: CGFloat) -> Int {
        cardMidYs.filter { $0 < pointY }.count
    }

    /// The sort order for a card dropped between two neighbours. Missing neighbours extend the ends of the list.
    static func sortOrder(above: Double?, below: Double?, fallback: Double) -> Double {
        switch (above, below) {
        case (nil, nil): fallback
        case (nil, let next?): next - 1
        case (let prev?, nil): prev + 1
        case (let prev?, let next?): (prev + next) / 2
        }
    }
}
