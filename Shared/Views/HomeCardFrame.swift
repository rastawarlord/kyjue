import SwiftUI

/// Scales Home's card text with the window, so cards stay readable when the window is resized.
enum HomeScale {
    /// The window size where text is at its normal size. Smaller windows shrink text, larger ones grow it, within limits.
    static let reference = CGSize(width: 1280, height: 820)

    static func factor(for size: CGSize) -> CGFloat {
        let ratio = min(size.width / reference.width, size.height / reference.height)
        return min(max(ratio, 0.75), 1.5)
    }
}

extension HomeCardID {
    /// The menu page a double-click on this card opens.
    var section: AppSection {
        switch self {
        case .status: .board
        case .flow: .workItems
        case .types: .workItems
        case .activity: .board
        case .epics: .timeline
        }
    }
}

/// What the user chose from a card's menu or dropped onto it.
enum HomeCardAction {
    case moveUp, moveDown, moveToNewRow, delete
    /// Another card was dropped onto this one. The associated value is the dragged card.
    case dropped(HomeCardID)
}

/// A Home card. It takes its size from the grid around it. Its title size scales with the window.
struct HomeCardFrame<Content: View>: View {
    let id: HomeCardID
    let titleSize: CGFloat
    var titleColor: Color = .primary
    var centerTitle = false
    let onAction: (HomeCardAction) -> Void
    /// Opens the menu page this card is about. Runs on double-click.
    let onOpen: () -> Void
    @ViewBuilder let content: Content

    @State private var isDropTargeted = false

    init(
        id: HomeCardID,
        titleSize: CGFloat,
        titleColor: Color = .primary,
        centerTitle: Bool = false,
        onAction: @escaping (HomeCardAction) -> Void,
        onOpen: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.id = id
        self.titleSize = titleSize
        self.titleColor = titleColor
        self.centerTitle = centerTitle
        self.onAction = onAction
        self.onOpen = onOpen
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appCardBackground))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture(count: 2) { onOpen() }
        .help("Double-click to open \(id.section.title)")
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor, lineWidth: 2)
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let dragged = HomeCardID(rawValue: raw), dragged != id else { return false }
            onAction(.dropped(dragged))
            return true
        } isTargeted: { isDropTargeted = $0 }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .help("Drag onto another card to put this card in its row")
                .draggable(id.rawValue)
            Text(id.title)
                .font(Appearance.system(size: titleSize, weight: .bold))
                .foregroundStyle(titleColor)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: centerTitle ? .center : .leading)
            Menu {
                Button("Move Up a Row") { onAction(.moveUp) }
                Button("Move Down a Row") { onAction(.moveDown) }
                Button("Move to Its Own Row at the Bottom") { onAction(.moveToNewRow) }
                Divider()
                Button("Delete Card", role: .destructive) { onAction(.delete) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Card options")
        }
    }
}

/// A thin bar between two cards in a row (`isColumn` true) or between two rows (false).
/// Dragging it moves the boundary, so one card grows as its neighbour shrinks. Neither can reach zero.
struct HomeDivider: View {
    let isColumn: Bool
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void

    var body: some View {
        Color.clear
            .frame(width: isColumn ? 16 : nil, height: isColumn ? nil : 16)
            .frame(maxWidth: isColumn ? 16 : .infinity, maxHeight: isColumn ? .infinity : 16)
            .overlay {
                Capsule()
                    .fill(.secondary.opacity(0.35))
                    .frame(width: isColumn ? 4 : 56, height: isColumn ? 56 : 4)
            }
            .contentShape(Rectangle())
            .help(isColumn ? "Drag left or right to change this card's width" : "Drag up or down to change this row's height")
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in onChange(amount(value)) }
                    .onEnded { value in onEnd(amount(value)) }
            )
    }

    private func amount(_ value: DragGesture.Value) -> CGFloat {
        isColumn ? value.translation.width : value.translation.height
    }
}
