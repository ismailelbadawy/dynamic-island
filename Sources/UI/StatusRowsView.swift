import AppKit
import Domain
import SwiftUI

/// The hovered island's Control Center-style rows: an icon, a title and detail, and one control at the end.
struct StatusRowsView: View {
    let viewModel: IslandViewModel

    var body: some View {
        let rows = viewModel.hoveredStatusRows
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                rowView(row)
                    .frame(height: row == .media ? IslandLayout.mediaRowHeight : IslandLayout.statusRowHeight)
                    .overlay(alignment: .bottom) {
                        if index < rows.count - 1 {
                            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                        }
                    }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, IslandLayout.statusRowsVerticalPadding - 6)
    }

    @ViewBuilder
    private func rowView(_ row: IslandViewModel.StatusRow) -> some View {
        switch row {
        case .media: MediaRowView(viewModel: viewModel)
        case .keepAwake: KeepAwakeRowView(viewModel: viewModel)
        case .claude: ClaudeRowView(viewModel: viewModel)
        }
    }
}

/// The shared row shape: a tile (36 pt, or 48 pt for artwork), two lines of text, then the row's control.
private struct StatusRowLayout<Tile: View, TitleAccessory: View, Control: View>: View {
    let title: String
    let detail: String
    var tileSide: CGFloat = 36
    var tileGlow: Color?
    @ViewBuilder let tile: Tile
    @ViewBuilder var titleAccessory: TitleAccessory
    @ViewBuilder let control: Control

    var body: some View {
        let corner = tileSide / 4
        HStack(spacing: 12) {
            tile
                .frame(width: tileSide, height: tileSide)
                .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(.white.opacity(0.08)))
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .shadow(color: (tileGlow ?? .clear).opacity(0.45), radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    titleAccessory
                }
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.62))
            }
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            control
        }
    }
}

extension StatusRowLayout where TitleAccessory == EmptyView {
    init(
        title: String,
        detail: String,
        @ViewBuilder tile: () -> Tile,
        @ViewBuilder control: () -> Control
    ) {
        self.init(title: title, detail: detail, tile: tile, titleAccessory: { EmptyView() }, control: control)
    }
}

struct MediaRowView: View {
    let viewModel: IslandViewModel

    var body: some View {
        StatusRowLayout(
            title: viewModel.mediaTitle,
            detail: viewModel.mediaDetail,
            tileSide: 48,
            tileGlow: viewModel.isMediaArtworkFromClosedPlayer ? nil : viewModel.mediaAccent.map { Color($0) }
        ) {
            artwork
        } titleAccessory: {
            if viewModel.showsMediaOnCompactIsland {
                WaveformView(
                    isPlaying: viewModel.isMediaPlaying,
                    tint: viewModel.mediaAccent.map { Color($0) } ?? .white,
                    barWidth: 2,
                    spacing: 1.5,
                    maximumHeight: 10
                )
                .fixedSize()
            }
        } control: {
            HStack(spacing: 10) {
                if viewModel.showsSkipControls {
                    mediaButton("backward.end.fill", label: "Previous track", size: 26) {
                        viewModel.sendMediaCommand(.previousTrack)
                    }
                }
                mediaButton(
                    viewModel.isMediaPlaying ? "pause.fill" : "play.fill",
                    label: viewModel.isMediaPlaying ? "Pause" : "Play",
                    size: 30,
                    isFilled: true
                ) {
                    viewModel.sendMediaCommand(.togglePlayPause)
                }
                .disabled(!viewModel.canPlayOrPause)
                if viewModel.showsSkipControls {
                    mediaButton("forward.end.fill", label: "Next track", size: 26) {
                        viewModel.sendMediaCommand(.nextTrack)
                    }
                }
            }
        }
    }

    /// The track's artwork, kept (dimmed) after its player quits; a note until the artwork arrives.
    @ViewBuilder
    private var artwork: some View {
        if let image = viewModel.mediaArtwork {
            Image(decorative: image, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .opacity(viewModel.isMediaArtworkFromClosedPlayer ? 0.5 : 1)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "music.note")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(viewModel.media.track == nil ? Color.quietGrey : .white.opacity(0.8))
                .accessibilityHidden(true)
        }
    }

    private func mediaButton(
        _ symbol: String,
        label: String,
        size: CGFloat,
        isFilled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(isFilled ? Color.white.opacity(0.16) : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
    }
}

struct KeepAwakeRowView: View {
    let viewModel: IslandViewModel

    var body: some View {
        // Ticks so the "42 min left" countdown stays current while the row is open.
        TimelineView(.periodic(from: .now, by: 15)) { _ in
            row
        }
    }

    private var row: some View {
        StatusRowLayout(title: viewModel.keepAwakeTitle, detail: viewModel.keepAwakeDetail(at: .now)) {
            Image(systemName: "cup.and.saucer")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(cupColor)
                .accessibilityHidden(true)
        } control: {
            HStack(spacing: 4) {
                ForEach(KeepAwakeDuration.allCases, id: \.self) { duration in
                    pill(for: duration)
                }
                IslandSwitch(isOn: viewModel.keepAwake.isOn, tint: .keepAwakeYellow, label: "Keep awake") {
                    viewModel.toggleKeepAwake()
                }
                .padding(.leading, 6)
            }
        }
    }

    private var cupColor: Color {
        switch viewModel.keepAwakeLook {
        case .heldByIsland: .keepAwakeYellow
        case .heldByAnotherApp: .keepAwakeOrange
        case .off: .quietGrey
        }
    }

    private func pill(for duration: KeepAwakeDuration) -> some View {
        let isSelected = viewModel.isSelectedKeepAwakeDuration(duration)
        return Button {
            viewModel.keepAwake(for: duration)
        } label: {
            Text(duration.label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isSelected ? Color.black.opacity(0.85) : .white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? Color.keepAwakeYellow : Color.white.opacity(0.1)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(accessibilityLabel(for: duration))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accessibilityLabel(for duration: KeepAwakeDuration) -> String {
        switch duration {
        case .oneHour: "Keep awake for 1 hour"
        case .fourHours: "Keep awake for 4 hours"
        case .indefinitely: "Keep awake until turned off"
        }
    }
}

struct ClaudeRowView: View {
    let viewModel: IslandViewModel

    var body: some View {
        Button {
            viewModel.openSessionFromStatusRow()
        } label: {
            StatusRowLayout(title: "Claude Code", detail: viewModel.claudeSummary) {
                Image(systemName: "apple.terminal")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white)
                    .accessibilityHidden(true)
            } control: {
                HStack(spacing: 4) {
                    ForEach(viewModel.chips) { chip in
                        ChipView(chip: chip, diameter: 14)
                    }
                    if viewModel.canOpenSessionFromStatus {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.quietGrey)
                            .padding(.leading, 2)
                    }
                }
                .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!viewModel.canOpenSessionFromStatus)
        .accessibilityHint("Opens a Claude Code session")
    }
}

/// Dims a control while pressed, without the default bezel.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A small switch drawn by SwiftUI itself. AppKit's `NSSwitch` would be the one platform view in the island, and
/// platform views cannot be flattened into the island's single drawing layer (see `IslandView`).
struct IslandSwitch: View {
    let isOn: Bool
    let tint: Color
    let label: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size = CGSize(width: 32, height: 18)
    private static let knobInset: CGFloat = 2

    var body: some View {
        Button(action: action) {
            let knob = Self.size.height - 2 * Self.knobInset
            Capsule()
                .fill(isOn ? tint : Color.white.opacity(0.22))
                .frame(width: Self.size.width, height: Self.size.height)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                        .frame(width: knob, height: knob)
                        .padding(Self.knobInset)
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.15), value: isOn)
                .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}
