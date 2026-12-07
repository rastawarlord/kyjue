import Foundation

/// The cards on Home. The raw values are saved in each account's layout, so do not rename them.
enum HomeCardID: String, CaseIterable, Codable, Sendable {
    case status, flow, types, activity, epics

    var title: String {
        switch self {
        case .status: "Status Overview"
        case .flow: "Created vs Resolved (8 weeks)"
        case .types: "Work Items Types"
        case .activity: "Recent Activity"
        case .epics: "Epic Progress"
        }
    }
}

/// A card's share of its row's width. The shares in one row add up to 1.
struct HomeCardSlot: Codable, Equatable, Sendable {
    var id: HomeCardID
    var width: Double
}

/// A row of cards. `height` is the row's share of the grid height, compared with the other rows.
struct HomeRow: Codable, Equatable, Sendable {
    var height: Double
    var cards: [HomeCardSlot]
}

/// Every card on Home, in rows, top to bottom.
struct HomeLayout: Codable, Equatable, Sendable {
    var rows: [HomeRow]

    func row(of id: HomeCardID) -> Int? {
        rows.firstIndex { $0.cards.contains { $0.id == id } }
    }

    var placed: Set<HomeCardID> {
        Set(rows.flatMap { $0.cards.map(\.id) })
    }
}

/// Arranges the Home cards. Every rule keeps cards from overlapping, keeps every card at least a minimum size,
/// and never removes a row's last card without also removing the row.
enum HomeCardLayout {
    /// More cards than this in one row would be too narrow to read.
    static let maxCardsPerRow = 3
    /// The smallest share of a row's width a card can be resized to. A card never reaches zero.
    static let minCardShare = 0.15
    /// The smallest weight a row can be resized to.
    static let minRowShare = 0.25

    /// Four cards in two rows, then Epic Progress across the page.
    static let defaultLayout = HomeLayout(rows: [
        HomeRow(height: 1, cards: [HomeCardSlot(id: .status, width: 0.5), HomeCardSlot(id: .flow, width: 0.5)]),
        HomeRow(height: 1, cards: [HomeCardSlot(id: .types, width: 0.5), HomeCardSlot(id: .activity, width: 0.5)]),
        HomeRow(height: 0.8, cards: [HomeCardSlot(id: .epics, width: 1)]),
    ])

    // MARK: - Saving

    /// The layout from an account's saved JSON. Empty or unreadable JSON gives the default layout.
    /// The first version of this layout is read too, so the change does not reset anything.
    static func decode(_ json: String) -> HomeLayout {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return defaultLayout }
        if let layout = try? JSONDecoder().decode(HomeLayout.self, from: data) {
            return normalized(layout)
        }
        if let legacy = try? JSONDecoder().decode([LegacyCard].self, from: data) {
            return normalized(migrate(legacy))
        }
        return defaultLayout
    }

    static func encode(_ layout: HomeLayout) -> String {
        guard let data = try? JSONEncoder().encode(normalized(layout)) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Repairs a layout. Duplicate and unknown cards are dropped, missing cards are added in a new row at the bottom,
    /// widths are made to add up to 1, and empty rows are removed.
    static func normalized(_ layout: HomeLayout) -> HomeLayout {
        var seen = Set<HomeCardID>()
        var rows: [HomeRow] = []
        for row in layout.rows {
            let cards = row.cards.filter { seen.insert($0.id).inserted }.prefix(maxCardsPerRow)
            guard !cards.isEmpty else { continue }
            rows.append(HomeRow(height: max(row.height, minRowShare), cards: shares(Array(cards))))
        }
        for id in HomeCardID.allCases where !seen.contains(id) {
            rows.append(HomeRow(height: 1, cards: [HomeCardSlot(id: id, width: 1)]))
        }
        return rows.isEmpty ? defaultLayout : HomeLayout(rows: rows)
    }

    /// Scales widths to add up to 1. If any card would fall below the minimum, the row is made even instead.
    private static func shares(_ cards: [HomeCardSlot]) -> [HomeCardSlot] {
        let total = cards.reduce(0) { $0 + max($1.width, 0) }
        guard total > 0 else { return equalized(cards) }
        let scaled = cards.map { HomeCardSlot(id: $0.id, width: max($0.width, 0) / total) }
        return scaled.allSatisfy({ $0.width >= minCardShare - 1e-9 }) ? scaled : equalized(cards)
    }

    /// Makes every card in a row the same width. This is the snap-to-fit when a card joins or leaves a row.
    private static func equalized(_ cards: [HomeCardSlot]) -> [HomeCardSlot] {
        guard !cards.isEmpty else { return cards }
        let share = 1 / Double(cards.count)
        return cards.map { HomeCardSlot(id: $0.id, width: share) }
    }

    // MARK: - Resizing

    /// Moves the boundary between two neighbouring cards in one row. `fraction` is a share of the row's width.
    /// Neither card can shrink below `minCardShare`.
    static func resizeColumns(_ layout: HomeLayout, row: Int, divider: Int, by fraction: Double) -> HomeLayout {
        guard layout.rows.indices.contains(row), layout.rows[row].cards.indices.contains(divider + 1) else { return layout }
        var result = layout
        var cards = result.rows[row].cards
        let pair = cards[divider].width + cards[divider + 1].width
        let left = min(max(cards[divider].width + fraction, minCardShare), pair - minCardShare)
        cards[divider].width = left
        cards[divider + 1].width = pair - left
        result.rows[row].cards = cards
        return result
    }

    /// Moves the boundary between two neighbouring rows. `weight` is a change in the rows' height weights.
    /// Neither row can shrink below `minRowShare`.
    static func resizeRows(_ layout: HomeLayout, divider: Int, by weight: Double) -> HomeLayout {
        guard layout.rows.indices.contains(divider + 1) else { return layout }
        var result = layout
        let pair = result.rows[divider].height + result.rows[divider + 1].height
        let top = min(max(result.rows[divider].height + weight, minRowShare), pair - minRowShare)
        result.rows[divider].height = top
        result.rows[divider + 1].height = pair - top
        return result
    }

    /// How much one "Wider" or "Narrower" menu step changes a card's share of its row's width.
    static let widthStep = 0.1
    /// How much one "Taller" or "Shorter" menu step changes a row's height weight.
    static let heightStep = 0.2

    /// Changes a card's width share by `fraction`. The space comes from or goes to the neighbour on the right,
    /// or on the left when the card is the last one in its row. A card alone in its row has no width to change.
    static func resizeCard(_ id: HomeCardID, widthBy fraction: Double, in layout: HomeLayout) -> HomeLayout {
        guard let row = layout.row(of: id),
              let index = layout.rows[row].cards.firstIndex(where: { $0.id == id }) else { return layout }
        if layout.rows[row].cards.indices.contains(index + 1) {
            return resizeColumns(layout, row: row, divider: index, by: fraction)
        }
        if index > 0 {
            return resizeColumns(layout, row: row, divider: index - 1, by: -fraction)
        }
        return layout
    }

    /// Changes the height weight of a card's row by `weight`. The space comes from or goes to the row below,
    /// or the row above when the card's row is the bottom one. A single row has no height to change.
    static func resizeCard(_ id: HomeCardID, heightBy weight: Double, in layout: HomeLayout) -> HomeLayout {
        guard let row = layout.row(of: id) else { return layout }
        if layout.rows.indices.contains(row + 1) {
            return resizeRows(layout, divider: row, by: weight)
        }
        if row > 0 {
            return resizeRows(layout, divider: row - 1, by: -weight)
        }
        return layout
    }

    // MARK: - Moving, adding, deleting

    /// Moves a card onto another card, to the position just before it. If that row is full, the card gets its own row above.
    static func drop(_ id: HomeCardID, onto target: HomeCardID, in layout: HomeLayout) -> HomeLayout {
        guard id != target, layout.placed.contains(target) else { return layout }
        let removed = removing(id, from: layout)
        guard let row = removed.row(of: target) else { return layout }
        return placing(id, inRow: row, before: target, in: removed)
    }

    /// Moves a card up or down one row. At the top or bottom it gets a new row of its own.
    static func move(_ id: HomeCardID, up: Bool, in layout: HomeLayout) -> HomeLayout {
        guard let source = layout.row(of: id) else { return layout }
        let target = up ? source - 1 : source + 1
        let sourceEmptied = layout.rows[source].cards.count == 1
        let removed = removing(id, from: layout)
        guard target >= 0, target < layout.rows.count else {
            return insertingRow(id, at: up ? 0 : removed.rows.count, in: removed)
        }
        let destination = sourceEmptied && target > source ? target - 1 : target
        return placing(id, inRow: destination, before: nil, in: removed)
    }

    /// Gives a card a row of its own at the bottom of the page.
    static func moveToNewRow(_ id: HomeCardID, in layout: HomeLayout) -> HomeLayout {
        guard layout.placed.contains(id) else { return layout }
        return insertingRow(id, at: layout.rows.count, in: removing(id, from: layout))
    }

    /// Takes a card off the page. Its row snaps to fit the remaining cards.
    static func delete(_ id: HomeCardID, in layout: HomeLayout) -> HomeLayout {
        removing(id, from: layout)
    }

    /// Puts a card that is not on the page back, in a new row at the bottom.
    static func add(_ id: HomeCardID, in layout: HomeLayout) -> HomeLayout {
        guard !layout.placed.contains(id) else { return layout }
        return insertingRow(id, at: layout.rows.count, in: layout)
    }

    // MARK: - Private helpers

    private static func removing(_ id: HomeCardID, from layout: HomeLayout) -> HomeLayout {
        var result = layout
        for index in result.rows.indices where result.rows[index].cards.contains(where: { $0.id == id }) {
            result.rows[index].cards.removeAll { $0.id == id }
            result.rows[index].cards = equalized(result.rows[index].cards)
        }
        result.rows.removeAll { $0.cards.isEmpty }
        return result
    }

    private static func placing(_ id: HomeCardID, inRow index: Int, before target: HomeCardID?, in layout: HomeLayout) -> HomeLayout {
        guard layout.rows.indices.contains(index) else {
            return insertingRow(id, at: layout.rows.count, in: layout)
        }
        guard layout.rows[index].cards.count < maxCardsPerRow else {
            return insertingRow(id, at: index, in: layout)
        }
        var result = layout
        let cards = result.rows[index].cards
        let position = target.flatMap { t in cards.firstIndex { $0.id == t } } ?? cards.count
        result.rows[index].cards.insert(HomeCardSlot(id: id, width: 0), at: position)
        result.rows[index].cards = equalized(result.rows[index].cards)
        return result
    }

    private static func insertingRow(_ id: HomeCardID, at index: Int, in layout: HomeLayout) -> HomeLayout {
        var result = layout
        let position = min(max(index, 0), result.rows.count)
        result.rows.insert(HomeRow(height: 1, cards: [HomeCardSlot(id: id, width: 1)]), at: position)
        return result
    }

    /// The first version of Home stored a flat list. Cards that were side by side become one row.
    private struct LegacyCard: Decodable {
        var id: HomeCardID
        var fullWidth: Bool
        var height: Double
    }

    private static func migrate(_ cards: [LegacyCard]) -> HomeLayout {
        var groups: [[LegacyCard]] = []
        var pending: LegacyCard?
        for card in cards {
            if card.fullWidth {
                if let waiting = pending { groups.append([waiting]); pending = nil }
                groups.append([card])
            } else if let waiting = pending {
                groups.append([waiting, card])
                pending = nil
            } else {
                pending = card
            }
        }
        if let waiting = pending { groups.append([waiting]) }
        // Old heights were in points. Scale them so the tallest row has weight 1.
        let averages = groups.map { group in group.map(\.height).reduce(0, +) / Double(group.count) }
        let tallest = max(averages.max() ?? 1, 1)
        return HomeLayout(rows: zip(groups, averages).map { group, average in
            HomeRow(height: average / tallest, cards: equalized(group.map { HomeCardSlot(id: $0.id, width: 0) }))
        })
    }
}
