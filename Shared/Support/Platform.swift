import SwiftUI

/// Cross-platform helpers so shared views compile on iOS, iPadOS, macOS, and watchOS.
extension View {
    /// `navigationBarTitleDisplayMode(.inline)` exists only on iOS and iPadOS.
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// `textInputAutocapitalization` exists only on iOS and iPadOS.
    @ViewBuilder
    func autocapitalizationNever() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func autocapitalizationCharacters() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.characters)
        #else
        self
        #endif
    }

    /// iPad uses `.plain` so rows sit on the theme background, like the Mac's `.inset` rows.
    @ViewBuilder
    func groupedListStyle() -> some View {
        #if os(macOS)
        self.listStyle(.inset)
        #else
        // iOS and watchOS have no .inset list style.
        self.listStyle(.plain)
        #endif
    }
}

extension Color {
    /// Page background, from the current appearance.
    @MainActor static var appGroupedBackground: Color { Appearance.background }

    /// Card and panel background, from the current appearance.
    @MainActor static var appCardBackground: Color { Appearance.surface }

    /// Subtle fill for pills and counters, from the current appearance.
    @MainActor static var appFill: Color { Appearance.fill }
}
