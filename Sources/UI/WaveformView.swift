import SwiftUI

/// A few rounded bars that sway gently while a track plays and settle into a low, still line when it pauses.
///
/// The bars follow overlapping slow sine waves, not the audio itself: the island can't hear the player, and
/// a calm, steady motion is easier to live with beside the notch than a jumpy meter. The timeline stops
/// while paused, while the content is hidden, and with Reduce Motion on, so a paused island costs nothing.
struct WaveformView: View {
    let isPlaying: Bool
    var tint: Color = .white
    var barCount = 4
    var barWidth: CGFloat = 2.5
    var spacing: CGFloat = 2
    var maximumHeight: CGFloat = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isIslandContentVisible) private var isVisible

    private var minimumHeight: CGFloat { barWidth }
    private var isAnimating: Bool { isPlaying && isVisible && !reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isAnimating)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(tint)
                        .frame(width: barWidth, height: height(ofBar: index, at: time))
                }
            }
            .frame(height: maximumHeight)
        }
        .opacity(isPlaying ? 1 : 0.55)
        .animation(.spring(duration: 0.45, bounce: 0), value: isPlaying)
        .accessibilityHidden(true)
    }

    private func height(ofBar index: Int, at time: TimeInterval) -> CGFloat {
        guard isPlaying else { return minimumHeight }
        guard !reduceMotion else { return Self.restingLevels[index % Self.restingLevels.count] * maximumHeight }
        let bar = Double(index)
        // Two slow waves per bar, out of step with their neighbours, so the bars never move as one.
        let slow = sin(time * (2.1 + bar * 0.37) + bar * 1.7)
        let quick = sin(time * (3.3 + bar * 0.53) + bar * 0.9)
        let level = 0.55 + 0.3 * slow + 0.15 * quick
        return minimumHeight + (maximumHeight - minimumHeight) * CGFloat(min(max(level, 0), 1))
    }

    /// A still, uneven skyline for Reduce Motion: it still says "playing" without moving.
    private static let restingLevels: [CGFloat] = [0.55, 0.9, 0.7, 0.45]
}

extension Color {
    init(_ accent: ArtworkAccent) {
        self.init(.sRGB, red: accent.red, green: accent.green, blue: accent.blue)
    }
}
