import CoreGraphics

/// The island's sizes for each state, wrapping the screen's camera notch when there is one.
///
/// With a notch the black shape grows out of the notch: compact content sits left and right of it,
/// banner and card content sit below it.
public struct IslandLayout: Equatable, Sendable {
    /// Room beside the notch for the chips (left) and the waiting counter (right).
    public static let compactSideWidth: CGFloat = 112
    /// Narrow room beside the notch for the quiet state's dot (left) and session count (right).
    public static let quietSideWidth: CGFloat = 40
    public static let quietSizeWithoutNotch = CGSize(width: 72, height: 32)
    public static let compactSizeWithoutNotch = CGSize(width: 210, height: 34)
    public static let bannerContentHeight: CGFloat = 40
    public static let ticketContentHeight: CGFloat = 176
    public static let ticketContentHeightWithNextInLine: CGFloat = 198
    /// The extra row of read-only options under a multiple-choice question.
    public static let optionsRowHeight: CGFloat = 26
    private static let minimumBannerWidth: CGFloat = 380
    private static let minimumTicketWidth: CGFloat = 430

    public let notchSize: CGSize?

    public init(notchSize: CGSize?) {
        self.notchSize = notchSize
    }

    public var quietSize: CGSize {
        guard let notchSize else { return Self.quietSizeWithoutNotch }
        return CGSize(width: notchSize.width + 2 * Self.quietSideWidth, height: notchSize.height)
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

    public func ticketSize(hasNextInLine: Bool, hasOptions: Bool = false) -> CGSize {
        let baseHeight = hasNextInLine ? Self.ticketContentHeightWithNextInLine : Self.ticketContentHeight
        let contentHeight = baseHeight + (hasOptions ? Self.optionsRowHeight : 0)
        return CGSize(width: max(Self.minimumTicketWidth, compactSize.width), height: contentTopInset + contentHeight)
    }
}
