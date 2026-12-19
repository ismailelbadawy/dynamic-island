import CoreGraphics

/// The island's sizes for each state, wrapping the screen's camera notch when there is one.
///
/// With a notch the black shape grows out of the notch: compact content sits left and right of it,
/// banner and card content sit below it.
public struct IslandLayout: Equatable, Sendable {
    /// Room beside the notch for the chips (left) and the waiting counter (right).
    public static let compactSideWidth: CGFloat = 112
    /// Narrow room beside the notch for the quiet state's dot and keep-awake cup (left) and session count (right).
    public static let quietSideWidth: CGFloat = 40
    public static let quietSizeWithoutNotch = CGSize(width: 72, height: 32)
    /// Room beside the notch, while a track plays or is paused, for the session count and keep-awake cup (left)
    /// and the track's artwork and waveform (right).
    public static let quietMediaSideWidth: CGFloat = 54
    public static let quietMediaSizeWithoutNotch = CGSize(width: 124, height: 32)
    public static let compactSizeWithoutNotch = CGSize(width: 210, height: 34)
    public static let bannerContentHeight: CGFloat = 40
    public static let ticketContentHeight: CGFloat = 176
    public static let ticketContentHeightWithNextInLine: CGFloat = 198
    /// The extra row of read-only options under a multiple-choice question.
    public static let optionsRowHeight: CGFloat = 26
    /// One Control Center-style row on the hovered island: a 36 pt icon with 10 pt above and below.
    public static let statusRowHeight: CGFloat = 56
    /// The media row, always the first status row: a 48 pt artwork tile with 8 pt above and below.
    public static let mediaRowHeight: CGFloat = 64
    /// Room above the first status row and below the last.
    public static let statusRowsVerticalPadding: CGFloat = 14
    /// The session list's header: a back button, the Claude logo and the sessions' summary.
    public static let sessionListHeaderHeight: CGFloat = 48
    /// One session in the list: its chip, name, source label and what it is doing.
    public static let sessionRowHeight: CGFloat = 46
    /// The most sessions the list shows; the rest are counted in the header.
    public static let maximumSessionListRows = 6
    private static let minimumStatusWidth: CGFloat = 420
    private static let minimumBannerWidth: CGFloat = 380
    private static let minimumTicketWidth: CGFloat = 430

    public let notchSize: CGSize?

    public init(notchSize: CGSize?) {
        self.notchSize = notchSize
    }

    public var quietSize: CGSize {
        quietSize(showsMedia: false)
    }

    /// The quiet island, a little wider while it also shows the track's artwork and waveform.
    public func quietSize(showsMedia: Bool) -> CGSize {
        guard let notchSize else { return showsMedia ? Self.quietMediaSizeWithoutNotch : Self.quietSizeWithoutNotch }
        let sideWidth = showsMedia ? Self.quietMediaSideWidth : Self.quietSideWidth
        return CGSize(width: notchSize.width + 2 * sideWidth, height: notchSize.height)
    }

    public var compactSize: CGSize {
        guard let notchSize else { return Self.compactSizeWithoutNotch }
        return CGSize(width: notchSize.width + 2 * Self.compactSideWidth, height: notchSize.height)
    }

    /// How far below the top edge banner and card content starts, to stay clear of the notch.
    public var contentTopInset: CGFloat {
        notchSize?.height ?? 0
    }

    public var bannerSize: CGSize {
        CGSize(
            width: max(Self.minimumBannerWidth, compactSize.width),
            height: contentTopInset + Self.bannerContentHeight
        )
    }

    /// The ticket card, with `statusRowCount` status rows under it.
    public func ticketSize(hasNextInLine: Bool, hasOptions: Bool = false, statusRowCount: Int = 0) -> CGSize {
        let baseHeight = hasNextInLine ? Self.ticketContentHeightWithNextInLine : Self.ticketContentHeight
        let contentHeight = baseHeight + (hasOptions ? Self.optionsRowHeight : 0)
        let width = max(Self.minimumTicketWidth, Self.minimumStatusWidth, compactSize.width)
        return CGSize(
            width: width,
            height: contentTopInset + contentHeight + statusRowsHeight(rowCount: statusRowCount)
        )
    }

    /// The hovered island when nothing waits: only the status rows under the notch.
    public func statusSize(rowCount: Int) -> CGSize {
        CGSize(
            width: max(Self.minimumStatusWidth, compactSize.width),
            height: contentTopInset + statusRowsHeight(rowCount: rowCount)
        )
    }

    /// The hovered island while it lists the Claude Code sessions, `rowCount` of them.
    public func sessionListSize(rowCount: Int) -> CGSize {
        let rows = min(rowCount, Self.maximumSessionListRows)
        return CGSize(
            width: max(Self.minimumStatusWidth, compactSize.width),
            height: contentTopInset + Self.sessionListHeaderHeight + CGFloat(rows) * Self.sessionRowHeight
                + Self.statusRowsVerticalPadding
        )
    }

    /// Room around the largest state for the island's spring to overshoot into.
    public static let canvasOvershootMargin: CGFloat = 24

    /// The fixed size of the transparent panel the island is drawn in: big enough for every state plus the
    /// spring's overshoot, so the window never resizes while the island animates.
    public var canvasSize: CGSize {
        let sizes = [
            quietSize(showsMedia: true),
            compactSize,
            bannerSize,
            ticketSize(hasNextInLine: true, hasOptions: true, statusRowCount: IslandLayout.maximumTicketStatusRows),
            statusSize(rowCount: IslandLayout.maximumStatusRows),
            sessionListSize(rowCount: IslandLayout.maximumSessionListRows),
        ]
        let margin = Self.canvasOvershootMargin
        return CGSize(
            width: (sizes.map(\.width).max() ?? 0) + 2 * margin,
            height: (sizes.map(\.height).max() ?? 0) + margin
        )
    }

    /// The most status rows under a ticket (media and keep-awake) and on their own (plus Claude).
    static let maximumTicketStatusRows = 2
    static let maximumStatusRows = 3

    /// The rows' height; the first row is always the taller media row.
    public func statusRowsHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return Self.mediaRowHeight + CGFloat(rowCount - 1) * Self.statusRowHeight + Self.statusRowsVerticalPadding
    }
}
