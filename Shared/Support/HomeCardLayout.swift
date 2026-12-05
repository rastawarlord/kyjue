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

/// One card's place and size on Home. Half-width cards share a row; full-width cards take a row.
struct HomeCardSetting: Codable, Equatable, Identifiable, Sendable {
    var id: HomeCardID
    var fullWidth: Bool
    /// Height in points.
    var height: Double
}

/// Stores and arranges each account's Home cards.
enum HomeCardLayout {
    static let heightRange: ClosedRange<Double> = 180...720

    /// The layout a new account starts with: four cards in two rows, then Epic Progress across the page.
    static let defaultCards: [HomeCardSetting] = [
        HomeCardSetting(id: .status, fullWidth: false, height: 300),
        HomeCardSetting(id: .flow, fullWidth: false, height: 300),
        HomeCardSetting(id: .types, fullWidth: false, height: 300),
        HomeCardSetting(id: .activity, fullWidth: false, height: 320),
        HomeCardSetting(id: .epics, fullWidth: true, height: 240),
    ]

    static func clampHeight(_ value: Double) -> Double {
        min(max(value, heightRange.lowerBound), heightRange.upperBound)
    }

    /// Reads a saved layout. Unknown or missing cards are added at their default place, and duplicates are dropped.
    static func decode(_ json: String) -> [HomeCardSetting] {
        guard let data = json.data(using: .utf8),
              let saved = try? JSONDecoder().decode([HomeCardSetting].self, from: data) else {
            return defaultCards
        }
        var seen = Set<HomeCardID>()
        var result: [HomeCardSetting] = []
        for var card in saved where !seen.contains(card.id) {
            seen.insert(card.id)
            card.height = clampHeight(card.height)
            result.append(card)
        }
        for card in defaultCards where !seen.contains(card.id) {
            result.append(card)
        }
        return result
    }

    static func encode(_ cards: [HomeCardSetting]) -> String {
        guard let data = try? JSONEncoder().encode(cards) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Groups cards into rows. Two half-width cards share a row. A half-width card with no partner takes the whole row.
    static func rows(_ cards: [HomeCardSetting]) -> [[HomeCardSetting]] {
        var rows: [[HomeCardSetting]] = []
        var pending: HomeCardSetting?
        for card in cards {
            if card.fullWidth {
                if let waiting = pending { rows.append([waiting]); pending = nil }
                rows.append([card])
            } else if let waiting = pending {
                rows.append([waiting, card])
                pending = nil
            } else {
                pending = card
            }
        }
        if let waiting = pending { rows.append([waiting]) }
        return rows
    }

    /// Moves `id` to sit just before `target`. Returns the cards unchanged when either card is missing.
    static func move(_ id: HomeCardID, before target: HomeCardID, in cards: [HomeCardSetting]) -> [HomeCardSetting] {
        guard id != target, let from = cards.firstIndex(where: { $0.id == id }) else { return cards }
        var result = cards
        let moving = result.remove(at: from)
        guard let to = result.firstIndex(where: { $0.id == target }) else { return cards }
        result.insert(moving, at: to)
        return result
    }
}
