import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Launch-argument hooks used only by the UI tests:
///   -kyjueWindowSize 900x700     sets the main window's content size
///   -kyjueStartSection board     opens a section at launch
/// Without these arguments the app behaves normally.
enum UITestHooks {
    static var startSection: AppSection? {
        UserDefaults.standard.string(forKey: "kyjueStartSection").flatMap(AppSection.init(rawValue:))
    }

    #if os(macOS)
    static func applyWindowSize() {
        guard let raw = UserDefaults.standard.string(forKey: "kyjueWindowSize") else { return }
        let parts = raw.split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2 else { return }
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first(where: { $0.isVisible }) else { return }
            window.setContentSize(NSSize(width: parts[0], height: parts[1]))
        }
    }
    #endif
}
