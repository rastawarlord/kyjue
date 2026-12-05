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

    /// `.insetGrouped` is iOS-only; macOS uses `.inset`.
    @ViewBuilder
    func groupedListStyle() -> some View {
        #if os(iOS)
        self.listStyle(.insetGrouped)
        #else
        self.listStyle(.inset)
        #endif
    }
}

extension Color {
    /// Page background (iOS: systemGroupedBackground, macOS: windowBackgroundColor).
    static var appGroupedBackground: Color {
        #if os(iOS)
        Color(.systemGroupedBackground)
        #elseif os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color.black
        #endif
    }

    /// Card / cell background.
    static var appCardBackground: Color {
        #if os(iOS)
        Color(.secondarySystemGroupedBackground)
        #elseif os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(white: 0.15)
        #endif
    }

    /// Subtle fill for pills and counters.
    static var appFill: Color {
        #if os(iOS)
        Color(.systemGray5)
        #elseif os(macOS)
        Color(nsColor: .quaternaryLabelColor)
        #else
        Color.gray.opacity(0.25)
        #endif
    }
}
