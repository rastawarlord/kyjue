import SwiftUI

/// A Home card you can move and resize. Drag the grip to move it, drag its right edge to change its width,
/// and drag its bottom edge to change its height. Other cards can be dropped onto it to take its place.
struct HomeCardFrame<Content: View>: View {
    let setting: HomeCardSetting
    let title: String
    let titleSize: Double
    var titleColor: Color = .primary
    var centerTitle = false
    let onChange: (HomeCardSetting) -> Void
    let onDropCard: (HomeCardID) -> Void
    @ViewBuilder let content: Content

    @GestureState private var heightDelta: CGFloat = 0
    @State private var isDropTargeted = false

    init(
        setting: HomeCardSetting,
        title: String,
        titleSize: Double,
        titleColor: Color = .primary,
        centerTitle: Bool = false,
        onChange: @escaping (HomeCardSetting) -> Void,
        onDropCard: @escaping (HomeCardID) -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.setting = setting
        self.title = title
        self.titleSize = titleSize
        self.titleColor = titleColor
        self.centerTitle = centerTitle
        self.onChange = onChange
        self.onDropCard = onDropCard
        self.content = content()
    }

    var body: some View {
        let height = HomeCardLayout.clampHeight(setting.height + heightDelta)
        VStack(alignment: .leading, spacing: 10) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appCardBackground))
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor, lineWidth: 2)
            }
        }
        .overlay(alignment: .trailing) { widthHandle }
        .overlay(alignment: .bottom) { heightHandle }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let id = HomeCardID(rawValue: raw) else { return false }
            onDropCard(id)
            return true
        } isTargeted: { isDropTargeted = $0 }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .help("Drag to move this card")
                .draggable(setting.id.rawValue)
            Text(title)
                .font(Appearance.system(size: titleSize, weight: .bold))
                .foregroundStyle(titleColor)
                .frame(maxWidth: .infinity, alignment: centerTitle ? .center : .leading)
            Menu {
                Button(setting.fullWidth ? "Make Half Width" : "Make Full Width") {
                    var changed = setting
                    changed.fullWidth.toggle()
                    onChange(changed)
                }
                Button("Taller") { resize(by: 40) }
                Button("Shorter") { resize(by: -40) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Card options")
        }
    }

    private func resize(by amount: Double) {
        var changed = setting
        changed.height = HomeCardLayout.clampHeight(setting.height + amount)
        onChange(changed)
    }

    /// A thin strip on the right edge. Dragging right past 80 points makes the card full width; left makes it half.
    private var widthHandle: some View {
        Color.clear
            .frame(width: 12)
            .contentShape(Rectangle())
            .help("Drag left or right to change width")
            .gesture(
                DragGesture()
                    .onEnded { value in
                        var changed = setting
                        if value.translation.width > 80 { changed.fullWidth = true }
                        if value.translation.width < -80 { changed.fullWidth = false }
                        if changed != setting { onChange(changed) }
                    }
            )
    }

    /// A grip at the bottom edge. Dragging it changes the height while you drag.
    private var heightHandle: some View {
        Capsule()
            .fill(.secondary.opacity(0.4))
            .frame(width: 56, height: 5)
            .frame(maxWidth: .infinity, minHeight: 16)
            .contentShape(Rectangle())
            .help("Drag up or down to change height")
            .gesture(
                DragGesture()
                    .updating($heightDelta) { value, state, _ in state = value.translation.height }
                    .onEnded { value in
                        var changed = setting
                        changed.height = HomeCardLayout.clampHeight(setting.height + value.translation.height)
                        onChange(changed)
                    }
            )
    }
}
