import SwiftUI

/// The Kyjue "K" tile. When animation is on, the K flickers with a warm, fire-like glow.
/// The setting belongs to the signed-in account, so callers pass it in.
struct AppLogo: View {
    let size: CGFloat
    var animated: Bool = true

    var body: some View {
        if animated {
            SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                tile(flicker: Self.flicker(at: context.date.timeIntervalSinceReferenceDate))
            }
        } else {
            tile(flicker: 0.35)
        }
    }

    /// Layered sine waves at different speeds, so the flame looks irregular rather than rhythmic.
    /// Returns a value from 0 (dim) to 1 (bright).
    static func flicker(at time: Double) -> Double {
        let wave = 0.5
            + 0.22 * sin(time * 7.3)
            + 0.14 * sin(time * 15.7 + 1.1)
            + 0.08 * sin(time * 31.9 + 2.3)
        return min(1, max(0, wave))
    }

    private func tile(flicker: Double) -> some View {
        RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
            .fill(KyjuePalette.blue.gradient)
            .frame(width: size, height: size)
            .overlay {
                Text("K")
                    .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .scaleEffect(1 + 0.04 * flicker)
                    .shadow(color: Color.orange.opacity(0.9 * flicker), radius: size * 0.22 * flicker)
                    .shadow(color: Color.yellow.opacity(0.7 * flicker), radius: size * 0.08 * flicker)
            }
    }
}
