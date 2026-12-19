import CoreGraphics
import Testing
import UI

private let notch = CGSize(width: 185, height: 32)

@Test func withoutNotchTheIslandKeepsItsOwnSizes() {
    let layout = IslandLayout(notchSize: nil)

    #expect(layout.compactSize == IslandLayout.compactSizeWithoutNotch)
    #expect(layout.contentTopInset == 0)
    #expect(layout.bannerSize.height == IslandLayout.bannerContentHeight)
}

@Test func compactIslandWrapsTheNotchWithRoomOnBothSides() {
    let layout = IslandLayout(notchSize: notch)

    #expect(layout.compactSize.height == notch.height)
    #expect(layout.compactSize.width == notch.width + 2 * IslandLayout.compactSideWidth)
}

@Test func bannerAndCardSitBelowTheNotchAndNeverNarrowerThanCompact() {
    let layout = IslandLayout(notchSize: notch)

    #expect(layout.contentTopInset == notch.height)
    #expect(layout.bannerSize.height == notch.height + IslandLayout.bannerContentHeight)
    #expect(layout.bannerSize.width >= layout.compactSize.width)
    #expect(layout.ticketSize(hasNextInLine: false).height == notch.height + IslandLayout.ticketContentHeight)
    #expect(layout.ticketSize(hasNextInLine: true).width >= layout.compactSize.width)
}

@Test func wideNotchWidensTheExpandedStates() {
    let layout = IslandLayout(notchSize: CGSize(width: 400, height: 38))

    #expect(layout.bannerSize.width == layout.compactSize.width)
    #expect(layout.ticketSize(hasNextInLine: false).width == layout.compactSize.width)
}

@Test func quietIslandUsesNarrowWingsBesideTheNotch() {
    let layout = IslandLayout(notchSize: notch)

    #expect(layout.quietSize == CGSize(width: notch.width + 2 * IslandLayout.quietSideWidth, height: notch.height))
    #expect(layout.quietSize.width < layout.compactSize.width)
}

@Test func quietIslandWithoutNotchIsASmallPill() {
    #expect(IslandLayout(notchSize: nil).quietSize == CGSize(width: 72, height: 32))
}

@Test(arguments: [nil, notch, CGSize(width: 400, height: 38)])
func theFixedCanvasHoldsEveryStateWithRoomToOvershoot(notchSize: CGSize?) {
    let layout = IslandLayout(notchSize: notchSize)
    let margin = IslandLayout.canvasOvershootMargin
    let states = [
        layout.quietSize,
        layout.compactSize,
        layout.bannerSize,
        layout.ticketSize(hasNextInLine: true, hasOptions: true, statusRowCount: 2),
        layout.statusSize(rowCount: 3),
        layout.sessionListSize(rowCount: 40),
    ]
    for state in states {
        #expect(layout.canvasSize.width >= state.width + 2 * margin)
        #expect(layout.canvasSize.height >= state.height + margin)
    }
}

@Test func sessionListGrowsPerSessionUpToItsLimit() {
    let layout = IslandLayout(notchSize: notch)
    let two = layout.sessionListSize(rowCount: 2)
    let three = layout.sessionListSize(rowCount: 3)

    #expect(three.height - two.height == IslandLayout.sessionRowHeight)
    #expect(
        layout.sessionListSize(rowCount: 40)
            == layout.sessionListSize(rowCount: IslandLayout.maximumSessionListRows)
    )
}
