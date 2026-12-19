import Domain
import SwiftUI

/// The black island that hangs from the top of the screen (wrapping the camera notch when there is one).
public struct IslandView: View {
    @State private var viewModel: IslandViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let resizeDuration = 0.22

    public init(viewModel: IslandViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        let size = viewModel.panelSize
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: cornerRadius, bottomTrailingRadius: cornerRadius)
        ZStack(alignment: .top) {
            shape.fill(.black)
            content
                .frame(width: size.width, height: size.height, alignment: .top)
                // Old content leaves at once and new content appears only once the shape has finished
                // resizing, so two states are never on screen together.
                .transition(contentTransition)
                .id(contentIdentity)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: Self.resizeDuration), value: viewModel.panelSize)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.presentation {
        case .ticket(let ticket):
            TicketCardView(viewModel: viewModel, ticket: ticket)
                .padding(.top, viewModel.layout.contentTopInset)
        case .banner(let banner):
            BannerView(banner: banner)
                .padding(.top, viewModel.layout.contentTopInset)
        case .quiet:
            quietContent
        case .compact:
            compactContent
        }
    }

    /// Changes whenever a different layout is shown, so SwiftUI swaps the content instead of morphing it.
    private var contentIdentity: String {
        switch viewModel.presentation {
        case .quiet: "quiet"
        case .compact: "compact"
        case .banner(let banner): "banner-\(banner.session.id.rawValue)"
        case .ticket(let ticket): "ticket-\(ticket.question.id.rawValue)"
        }
    }

    private var contentTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.12).delay(Self.resizeDuration)),
            removal: .identity
        )
    }

    private var cornerRadius: CGFloat {
        switch viewModel.presentation {
        case .quiet: viewModel.layout.notchSize == nil ? 16 : 10
        case .compact: viewModel.layout.notchSize == nil ? 14 : 12
        case .banner: 16
        case .ticket: 22
        }
    }

    @ViewBuilder
    private var quietContent: some View {
        let dot = Circle().fill(Color.quietGrey).frame(width: 7, height: 7)
        let count = Text(viewModel.workingSessionCountLabel)
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Color.quietGrey)
            .fixedSize()
        Group {
            if let notchSize = viewModel.layout.notchSize {
                HStack(spacing: 0) {
                    dot.frame(width: IslandLayout.quietSideWidth)
                    Color.clear.frame(width: notchSize.width)
                    count.frame(width: IslandLayout.quietSideWidth)
                }
                .frame(height: notchSize.height)
            } else {
                HStack(spacing: 8) {
                    dot
                    count
                }
                .frame(height: IslandLayout.quietSizeWithoutNotch.height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(viewModel.workingSessionCountLabel) sessions working, nothing waiting")
    }

    @ViewBuilder
    private var compactContent: some View {
        if let notchSize = viewModel.layout.notchSize {
            HStack(spacing: 0) {
                chipRow
                    .padding(.leading, 14)
                    .frame(width: IslandLayout.compactSideWidth, alignment: .leading)
                Color.clear.frame(width: notchSize.width)
                waitingCounter
                    .padding(.trailing, 14)
                    .frame(width: IslandLayout.compactSideWidth, alignment: .trailing)
            }
            .frame(height: notchSize.height)
        } else {
            HStack(spacing: 6) {
                chipRow
                Spacer(minLength: 8)
                waitingCounter
            }
            .padding(.horizontal, 14)
            .frame(height: IslandLayout.compactSizeWithoutNotch.height)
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
            Text(banner.questionFirstLine)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(height: IslandLayout.bannerContentHeight)
        .accessibilityElement(children: .combine)
    }
}

/// The ticket for the longest-waiting question.
struct TicketCardView: View {
    let viewModel: IslandViewModel
    let ticket: IslandViewModel.Ticket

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
                    Text("\(next.name) · question")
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
            Text("\(ticket.session.name) · \(ticket.session.host.application.displayName)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 12)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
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
            .task(id: chip.isWaiting && !reduceMotion) { updateRingPulse() }
            .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        if chip.isWaiting { return "\(chip.monogram), waiting for you" }
        if chip.isFinished { return "\(chip.monogram), done" }
        return chip.monogram
    }

    private func updateRingPulse() {
        guard chip.isWaiting, !reduceMotion else {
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
