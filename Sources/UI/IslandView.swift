import Domain
import SwiftUI

/// The black island that hangs from the top of the screen (wrapping the camera notch when there is one).
public struct IslandView: View {
    @State private var viewModel: IslandViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownBanner: IslandViewModel.Banner?

    public init(viewModel: IslandViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        let size = viewModel.panelSize
        let layout = viewModel.layout
        let shape = UnevenRoundedRectangle(
            bottomLeadingRadius: cornerRadius,
            bottomTrailingRadius: cornerRadius,
            style: .continuous
        )
        // Every state stays built and laid out at its own final size; a change of state only fades one layer
        // out and another in while the shape morphs. Building views (and their AppKit backing) on the first
        // frame of an animation is what made it stutter, and a fixed size per layer means nothing reflows.
        ZStack(alignment: .top) {
            shape.fill(.black)
            layer(.quiet, size: layout.quietSize(showsMedia: viewModel.showsMediaOnCompactIsland)) { quietContent }
            layer(.compact, size: layout.compactSize) { compactContent }
            layer(.banner, size: layout.bannerSize) { bannerContent }
            layer(.hovered, size: viewModel.hoveredSize) { hoveredContent }
        }
        // Top-aligned: the stack is as big as its largest layer, and every layer hangs from the top edge.
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        // Flattened into one Metal-drawn layer: SwiftUI otherwise backs the island with many AppKit views and
        // adds and removes them as states fade, which cost a dropped frame at the start of each animation.
        .drawingGroup()
        // The panel never resizes: it is a fixed transparent canvas and the island is drawn at its top centre.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : morphAnimation, value: size)
        .onChange(of: viewModel.banner, initial: true) { _, banner in
            // The banner layer keeps the last banner while it fades out.
            if let banner { shownBanner = banner }
        }
        // Another app's hold (`caffeinate`, a video player) comes and goes on its own; asking macOS now and
        // then keeps the closed island's cup honest without waiting for the next hover.
        .task {
            while !Task.isCancelled {
                viewModel.refreshKeepAwakeHolders()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private enum Layer {
        case quiet, compact, banner, hovered
    }

    private var visibleLayer: Layer {
        switch viewModel.presentation {
        case .quiet: .quiet
        case .compact: .compact
        case .banner: .banner
        case .ticket, .status: .hovered
        }
    }

    private func layer(_ layer: Layer, size: CGSize, @ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(width: size.width, height: size.height, alignment: .top)
            .modifier(IslandContentVisibility(isVisible: visibleLayer == layer, reduceMotion: reduceMotion))
    }

    /// Opening states spring out with a small overshoot, like the iPhone's island; closing ones settle without one.
    private var morphAnimation: Animation {
        switch viewModel.presentation {
        case .banner, .ticket, .status: IslandMotion.expand
        case .quiet, .compact: IslandMotion.collapse
        }
    }

    @ViewBuilder
    private var bannerContent: some View {
        if let shownBanner {
            BannerView(banner: shownBanner)
                .padding(.top, viewModel.layout.contentTopInset)
        }
    }

    /// The ticket for the front question, if any, above the status rows; or the list of sessions.
    @ViewBuilder
    private var hoveredContent: some View {
        Group {
            if viewModel.showsSessionList {
                SessionListView(viewModel: viewModel)
                    .transition(contentTransition)
            } else {
                ticketAndStatusRows
                    .transition(contentTransition)
            }
        }
        .padding(.top, viewModel.layout.contentTopInset)
    }

    private var ticketAndStatusRows: some View {
        VStack(spacing: 0) {
            if let ticket = viewModel.frontTicket {
                VStack(spacing: 0) {
                    TicketCardView(viewModel: viewModel, ticket: ticket)
                    Spacer(minLength: 0)
                    Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.horizontal, 20)
                }
                .transition(contentTransition)
                .id(ticket.question.id.rawValue)
            }
            StatusRowsView(viewModel: viewModel)
        }
    }

    /// The old state fades and blurs out quickly while the shape starts to move, and the new one blurs and
    /// fades in as the shape reaches it, so the two never compete and the island is never an empty blob.
    private var contentTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return AnyTransition(
            AsymmetricTransition(
                insertion: IslandContentTransition.hidden.animation(IslandMotion.contentIn),
                removal: IslandContentTransition.leaving.animation(IslandMotion.contentOut)
            )
        )
    }

    private var cornerRadius: CGFloat {
        switch viewModel.presentation {
        case .quiet: viewModel.layout.notchSize == nil ? 16 : 10
        case .compact: viewModel.layout.notchSize == nil ? 14 : 12
        case .banner: 16
        case .ticket, .status: 22
        }
    }

    @ViewBuilder
    private var quietContent: some View {
        if viewModel.showsMediaOnCompactIsland {
            quietMediaContent
        } else {
            quietSessionContent
        }
    }

    /// While a track plays or is paused: the sessions (and the keep-awake cup) left of the notch, and the track's
    /// artwork with its waveform right of it, so the artwork never sits beside the session count.
    @ViewBuilder
    private var quietMediaContent: some View {
        let leading = HStack(spacing: 5) {
            if !viewModel.board.sessions.isEmpty {
                HStack(spacing: 4) {
                    Circle().fill(Color.quietGrey).frame(width: 6, height: 6)
                    Text(viewModel.workingSessionCountLabel)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.quietGrey)
                        .fixedSize()
                }
            }
            keepAwakeCup
        }
        let trailing = HStack(spacing: 5) {
            CompactArtworkView(image: viewModel.mediaArtwork, isPlaying: viewModel.isMediaPlaying)
            compactWaveform
        }
        Group {
            if let notchSize = viewModel.layout.notchSize {
                HStack(spacing: 0) {
                    leading.frame(width: IslandLayout.quietMediaSideWidth)
                    Color.clear.frame(width: notchSize.width)
                    trailing.frame(width: IslandLayout.quietMediaSideWidth)
                }
                .frame(height: notchSize.height)
            } else {
                HStack(spacing: 8) {
                    leading
                    Spacer(minLength: 0)
                    trailing
                }
                .padding(.horizontal, 10)
                .frame(height: IslandLayout.quietMediaSizeWithoutNotch.height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quietAccessibilityLabel)
    }

    /// The sessions, the keep-awake state and the track, in the order the quiet island shows them.
    private var quietAccessibilityLabel: String {
        var parts = ["\(viewModel.workingSessionCountLabel) sessions working, nothing waiting"]
        if viewModel.showsKeepAwakeOnCompactIsland {
            parts.append(viewModel.compactKeepAwakeAccessibilityLabel)
        }
        if viewModel.showsMediaOnCompactIsland {
            parts.append(viewModel.compactMediaAccessibilityLabel)
        }
        return parts.joined(separator: ". ")
    }

    /// A small cup while the Mac is kept awake: yellow for the island's own hold, orange for another app's.
    @ViewBuilder
    private var keepAwakeCup: some View {
        if viewModel.showsKeepAwakeOnCompactIsland {
            KeepAwakeCupView(look: viewModel.keepAwakeLook)
        }
    }

    private var compactWaveform: some View {
        WaveformView(
            isPlaying: viewModel.isMediaPlaying,
            tint: viewModel.mediaAccent.map { Color($0) } ?? .white
        )
    }

    @ViewBuilder
    private var quietSessionContent: some View {
        let dot = Circle().fill(Color.quietGrey).frame(width: 7, height: 7)
        let count = Text(viewModel.workingSessionCountLabel)
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Color.quietGrey)
            .fixedSize()
        Group {
            if let notchSize = viewModel.layout.notchSize {
                HStack(spacing: 0) {
                    HStack(spacing: 5) {
                        dot
                        keepAwakeCup
                    }
                    .frame(width: IslandLayout.quietSideWidth)
                    Color.clear.frame(width: notchSize.width)
                    count.frame(width: IslandLayout.quietSideWidth)
                }
                .frame(height: notchSize.height)
            } else {
                HStack(spacing: 8) {
                    dot
                    count
                    keepAwakeCup
                }
                .frame(height: IslandLayout.quietSizeWithoutNotch.height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quietAccessibilityLabel)
    }

    @ViewBuilder
    private var compactContent: some View {
        if let notchSize = viewModel.layout.notchSize {
            HStack(spacing: 0) {
                chipRow
                    .padding(.leading, 14)
                    .frame(width: IslandLayout.compactSideWidth, alignment: .leading)
                Color.clear.frame(width: notchSize.width)
                trailingCompactItems
                    .padding(.trailing, 14)
                    .frame(width: IslandLayout.compactSideWidth, alignment: .trailing)
            }
            .frame(height: notchSize.height)
        } else {
            HStack(spacing: 6) {
                chipRow
                Spacer(minLength: 8)
                trailingCompactItems
            }
            .padding(.horizontal, 14)
            .frame(height: IslandLayout.compactSizeWithoutNotch.height)
        }
    }

    /// The waveform, while a track plays or is paused, the keep-awake cup, then the "N wait" counter.
    private var trailingCompactItems: some View {
        HStack(spacing: 7) {
            if viewModel.showsMediaOnCompactIsland {
                compactWaveform
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(viewModel.compactMediaAccessibilityLabel)
            }
            if viewModel.showsKeepAwakeOnCompactIsland {
                KeepAwakeCupView(look: viewModel.keepAwakeLook)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(viewModel.compactKeepAwakeAccessibilityLabel)
            }
            waitingCounter
        }
    }

    private var chipRow: some View {
        HStack(spacing: 6) {
            ForEach(viewModel.chips) { chip in
                ChipView(chip: chip, diameter: 20)
            }
        }
    }

    @ViewBuilder
    private var waitingCounter: some View {
        if let label = viewModel.waitingCountLabel {
            HStack(spacing: 5) {
                Circle().fill(Color.waitingBlue).frame(width: 7, height: 7)
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The short notification strip: who asks, and the first line of the question. No buttons.
struct BannerView: View {
    let banner: IslandViewModel.Banner

    var body: some View {
        HStack(spacing: 8) {
            ChipView(
                chip: IslandViewModel.Chip(
                    id: banner.session.id,
                    monogram: banner.session.monogram,
                    color: banner.session.color,
                    isWaiting: true
                ),
                diameter: 20
            )
            Text(banner.session.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize()
            SessionSourceBadge(source: banner.session.source, side: 13)
            Text(banner.questionFirstLine)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(height: IslandLayout.bannerContentHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(banner.session.name), \(banner.session.source.displayName): \(banner.questionFirstLine)"
        )
    }
}

/// The ticket for the longest-waiting question.
struct TicketCardView: View {
    let viewModel: IslandViewModel
    let ticket: IslandViewModel.Ticket
    @Environment(\.isIslandContentVisible) private var isVisible

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            questionText
            if !ticket.options.isEmpty {
                optionsRow
            }
            HStack(spacing: 8) {
                if ticket.question.isAnswerableOnIsland {
                    Button("Allow") { viewModel.allowFrontTicket() }
                        .buttonStyle(IslandButtonStyle(isPrimary: true))
                    Button("Deny") { viewModel.denyFrontTicket() }
                        .buttonStyle(IslandButtonStyle(isPrimary: false))
                } else {
                    Button("Open terminal ↗") { viewModel.openFrontTicketTerminal() }
                        .buttonStyle(IslandButtonStyle(isPrimary: true))
                }
                Button("Snooze") { viewModel.snoozeFrontTicket() }
                    .buttonStyle(IslandButtonStyle(isPrimary: false))
                    .help("Hide this question from the island for 1 minute")
                Spacer(minLength: 0)
            }
            if let next = ticket.nextInLine {
                HStack(spacing: 5) {
                    Text("next:")
                    ChipView(chip: miniChip(for: next), diameter: 13)
                    Text(next.name)
                    SessionSourceBadge(source: next.source, side: 11)
                        .opacity(0.7)
                    Text("· question")
                }
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var questionText: some View {
        if case .permission(let request, _) = ticket.question.kind {
            VStack(alignment: .leading, spacing: 4) {
                Text("Allow \(request.toolName)?")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(request.detail)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
        } else {
            Text(ticket.question.text)
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The choices of a multiple-choice question; the answer itself is given in the terminal.
    private var optionsRow: some View {
        HStack(spacing: 6) {
            ForEach(Array(ticket.options.enumerated()), id: \.offset) { _, option in
                Text(option)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 1))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Options: \(ticket.options.joined(separator: ", "))")
    }

    private var header: some View {
        HStack(spacing: 8) {
            ChipView(chip: miniChip(for: ticket.session, isWaiting: true), diameter: 18)
            Text(ticket.session.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            SessionSourceBadge(source: ticket.session.source, side: 14)
            Spacer(minLength: 12)
            // Ticks every second only while the card can be seen.
            TimelineView(.periodic(from: .now, by: isVisible ? 1 : 3600)) { _ in
                Text(viewModel.waitingLabel(for: ticket, at: .now))
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize()
            }
            .layoutPriority(1)
        }
    }

    private func miniChip(for session: Session, isWaiting: Bool = false) -> IslandViewModel.Chip {
        IslandViewModel.Chip(id: session.id, monogram: session.monogram, color: session.color, isWaiting: isWaiting)
    }
}

/// A session's monogram chip; a blue ring marks a waiting session.
struct ChipView: View {
    let chip: IslandViewModel.Chip
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isIslandContentVisible) private var isVisible
    @State private var isRingDimmed = false

    var body: some View {
        Text(chip.monogram)
            .font(.system(size: diameter * 0.5, weight: .semibold, design: .rounded))
            .foregroundStyle(chip.color.prefersDarkMonogram ? Color.black.opacity(0.75) : Color.white)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color(chip.color)))
            .padding(2.5)
            .overlay {
                if chip.isWaiting {
                    Circle()
                        .strokeBorder(Color.waitingBlue, lineWidth: 2)
                        .opacity(isRingDimmed ? 0.4 : 1)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if chip.isFinished && !chip.isWaiting {
                    Circle()
                        .fill(Color.doneGreen)
                        .frame(width: diameter * 0.35, height: diameter * 0.35)
                        .overlay(Circle().strokeBorder(.black, lineWidth: 1))
                }
            }
            .opacity(chip.isWaiting ? 1 : 0.45)
            .task(id: pulses) { updateRingPulse() }
            .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        if chip.isWaiting { return "\(chip.monogram), waiting for you" }
        if chip.isFinished { return "\(chip.monogram), done" }
        return chip.monogram
    }

    /// Hidden chips (in the closed island's laid-out hovered content) do not pulse, so they cost no frames.
    private var pulses: Bool {
        chip.isWaiting && !reduceMotion && isVisible
    }

    private func updateRingPulse() {
        guard pulses else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isRingDimmed = false }
            return
        }
        withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
            isRingDimmed = true
        }
    }
}

struct IslandButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(isPrimary ? Color.waitingBlue : Color.white.opacity(0.14))
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

/// The keep-awake cup beside the notch, tinted like the hovered island's keep-awake row.
struct KeepAwakeCupView: View {
    let look: KeepAwakeLook

    var body: some View {
        Image(systemName: "cup.and.saucer.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .fixedSize()
            .accessibilityHidden(true)
    }

    private var color: Color {
        switch look {
        case .heldByIsland: .keepAwakeYellow
        case .heldByAnotherApp: .keepAwakeOrange
        case .off: .quietGrey
        }
    }
}

/// The track's artwork beside the notch: a small rounded tile that dims a little while paused.
struct CompactArtworkView: View {
    let image: CGImage?
    let isPlaying: Bool
    var side: CGFloat = 18

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: side * 0.55, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.14))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
        .opacity(isPlaying ? 1 : 0.7)
        .animation(.easeInOut(duration: 0.3), value: isPlaying)
        .accessibilityHidden(true)
    }
}
