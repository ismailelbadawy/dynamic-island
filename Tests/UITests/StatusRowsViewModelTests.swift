import Application
import CoreGraphics
import Domain
import Testing
@testable import UI

@MainActor
private func makeViewModel(
    store: SessionBoardStore = Fixture.storeWithStartedSessions(),
    mediaStore: MediaStore = MediaStore(),
    monitor: StubPowerAssertionMonitor = StubPowerAssertionMonitor(),
    navigator: SpyTerminalNavigator = SpyTerminalNavigator()
) -> (IslandViewModel, KeepMacAwake) {
    let scheduler = ManualScheduler()
    let openTerminal = OpenTerminal(store: store, navigator: navigator)
    let keepMacAwake = KeepMacAwake(preventer: StubSleepPreventer(), monitor: monitor, scheduler: scheduler)
    let viewModel = IslandViewModel(
        store: store,
        announceNewQuestions: AnnounceNewQuestions(store: store, scheduler: scheduler),
        snoozeTicket: SnoozeTicket(store: store, scheduler: scheduler),
        openTerminal: openTerminal,
        answerPermission: AnswerPermission(store: store, pendingPermissions: PendingPermissions(scheduler: scheduler)),
        mediaStore: mediaStore,
        controlMedia: ControlMedia(store: mediaStore, controller: SpyMediaPlayerController()),
        keepMacAwake: keepMacAwake,
        openSessionFromStatus: OpenSessionFromStatus(store: store, openTerminal: openTerminal)
    )
    return (viewModel, keepMacAwake)
}

@MainActor
@Test func aWaitingTicketKeepsMediaAndKeepAwakeUnderItButNotClaude() {
    let store = Fixture.storeWithStartedSessions()
    let (viewModel, _) = makeViewModel(store: store)
    Fixture.ask(Fixture.webQuestion, in: store)

    viewModel.hoverChanged(true)

    #expect(viewModel.isExpanded)
    #expect(viewModel.statusRows == [.media, .keepAwake])
    #expect(
        viewModel.panelSize.height
            == viewModel.layout.ticketSize(hasNextInLine: false).height + viewModel.layout.statusRowsHeight(rowCount: 2)
    )
}

@MainActor
@Test func leavingTheIslandHidesTheStatusRows() {
    let (viewModel, _) = makeViewModel()
    viewModel.hoverChanged(true)
    viewModel.hoverChanged(false)

    #expect(viewModel.presentation == .quiet)
    #expect(viewModel.statusRows.isEmpty)
}

@MainActor
@Test func mediaRowShowsTheTrackOrTheLastOneHeard() {
    let mediaStore = MediaStore()
    let (viewModel, _) = makeViewModel(mediaStore: mediaStore)
    #expect(viewModel.mediaTitle == "Nothing playing")
    #expect(viewModel.mediaDetail == "Play something in Music or Spotify")
    #expect(!viewModel.canPlayOrPause)

    let track = Track(title: "Slow Tide", artist: "Mira Okafor", player: .music)
    mediaStore.update(.music, to: .playing(track))
    #expect(viewModel.mediaTitle == "Slow Tide")
    #expect(viewModel.mediaDetail == "Mira Okafor")
    #expect(viewModel.isMediaPlaying)
    #expect(viewModel.showsSkipControls)

    mediaStore.update(.music, to: .paused(track))
    #expect(viewModel.mediaTitle == "Slow Tide")
    #expect(viewModel.mediaDetail == "Mira Okafor · Paused")
    #expect(!viewModel.isMediaPlaying)
    #expect(viewModel.showsSkipControls)

    mediaStore.update(.music, to: .closed)
    #expect(viewModel.mediaTitle == "Slow Tide")
    #expect(viewModel.mediaDetail == "Last played in Music")
    #expect(viewModel.isMediaArtworkFromClosedPlayer)
    #expect(!viewModel.showsSkipControls)
    #expect(viewModel.canPlayOrPause)
}

@MainActor
@Test func keepAwakeRowTellsTheIslandsHoldFromAnotherApps() {
    let monitor = StubPowerAssertionMonitor()
    let (viewModel, keepMacAwake) = makeViewModel(monitor: monitor)
    #expect(viewModel.keepAwakeLook == .off)
    #expect(viewModel.keepAwakeTitle == "Keep awake")

    monitor.records = [
        PowerAssertionRecord(processID: 9, processName: "caffeinate", applicationName: nil, kind: .preventsSystemSleep)
    ]
    viewModel.hoverChanged(true)
    #expect(viewModel.keepAwakeLook == .heldByAnotherApp)
    #expect(viewModel.keepAwakeTitle == "Awake (another app)")
    #expect(viewModel.keepAwakeDetail(at: .now) == "Held by caffeinate")

    viewModel.keepAwake(for: .indefinitely)
    #expect(viewModel.keepAwakeLook == .heldByIsland)
    #expect(viewModel.keepAwakeDetail(at: .now) == "Until you turn it off")
    #expect(viewModel.isSelectedKeepAwakeDuration(.indefinitely))
    #expect(!viewModel.isSelectedKeepAwakeDuration(.oneHour))

    keepMacAwake.turnOff()
    #expect(viewModel.keepAwakeLook == .heldByAnotherApp)
}

@MainActor
@Test func claudeRowCountsSessionsAndOpensOne() {
    let store = Fixture.storeWithStartedSessions()
    let navigator = SpyTerminalNavigator()
    let (viewModel, _) = makeViewModel(store: store, navigator: navigator)
    store.update { $0.markFinished(Fixture.docs.id) }
    #expect(viewModel.claudeSummary == "2 working · 1 done")

    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()

    #expect(navigator.shownSessions == [Fixture.docs.id])
    #expect(!viewModel.isHovering)
}

@MainActor
@Test func claudeRowWithoutSessionsSaysSoAndOpensNothing() {
    let navigator = SpyTerminalNavigator()
    let (viewModel, _) = makeViewModel(store: SessionBoardStore(), navigator: navigator)

    viewModel.openSessionFromStatusRow()

    #expect(viewModel.claudeSummary == "No sessions")
    #expect(!viewModel.canOpenSessionFromStatus)
    #expect(navigator.shownSessions.isEmpty)
}

@Test(arguments: [
    (Duration.seconds(60 * 42), "42 min"),
    (Duration.seconds(60 * 42 - 30), "42 min"),
    (Duration.seconds(60 * 60), "1 h"),
    (Duration.seconds(60 * 65), "1 h 5 min"),
    (Duration.seconds(20), "1 min"),
    (Duration.zero, "Under 1 min"),
])
func keepAwakeTimeLeftRoundsUp(remaining: Duration, label: String) {
    #expect(KeepAwakeTimeFormatter.label(for: remaining) == label)
}

@Test func holderNamesReadAsAList() {
    #expect(ListFormatter.joined(["Safari"]) == "Safari")
    #expect(ListFormatter.joined(["Safari", "caffeinate"]) == "Safari and caffeinate")
    #expect(ListFormatter.joined(["Keynote", "Safari", "caffeinate"]) == "Keynote, Safari and caffeinate")
}

@Test func statusPanelSitsUnderTheNotchAndIsNeverNarrowerThanCompact() {
    let layout = IslandLayout(notchSize: CGSize(width: 185, height: 32))
    let size = layout.statusSize(rowCount: 3)

    #expect(
        size.height
            == 32 + IslandLayout.mediaRowHeight + 2 * IslandLayout.statusRowHeight
            + IslandLayout.statusRowsVerticalPadding
    )
    #expect(size.width >= layout.compactSize.width)
}

@MainActor
@Test func artworkIsDecodedOnceIntoASmallThumbnailWhenTheTrackChanges() throws {
    let mediaStore = MediaStore()
    let (viewModel, _) = makeViewModel(mediaStore: mediaStore)
    #expect(viewModel.mediaArtwork == nil)

    let artwork = try Fixture.pngArtwork(side: 600)
    let track = Track(title: "Slow Tide", artist: "Mira Okafor", player: .music, artwork: artwork)
    mediaStore.update(.music, to: .playing(track))

    let thumbnail = try #require(viewModel.mediaArtwork)
    #expect(thumbnail.width <= ArtworkThumbnail.maximumPixelSize)
    #expect(thumbnail.height <= ArtworkThumbnail.maximumPixelSize)

    mediaStore.update(.music, to: .paused(track))
    #expect(viewModel.mediaArtwork === thumbnail)
}

@MainActor
@Test func compactIslandKeepsTheMediaWhilePausedAndDropsItWhenThePlayerQuits() {
    let mediaStore = MediaStore()
    let (viewModel, _) = makeViewModel(store: SessionBoardStore(), mediaStore: mediaStore)
    viewModel.updateNotchSize(CGSize(width: 185, height: 32))
    #expect(!viewModel.showsMediaOnCompactIsland)
    #expect(viewModel.panelSize == viewModel.layout.quietSize)

    let track = Track(title: "Slow Tide", artist: "Mira Okafor", player: .music)
    mediaStore.update(.music, to: .playing(track))
    #expect(viewModel.showsMediaOnCompactIsland)
    #expect(viewModel.isMediaPlaying)
    #expect(viewModel.panelSize == viewModel.layout.quietSize(showsMedia: true))
    #expect(viewModel.compactMediaAccessibilityLabel == "Playing: Slow Tide by Mira Okafor")

    mediaStore.update(.music, to: .paused(track))
    #expect(viewModel.showsMediaOnCompactIsland)
    #expect(!viewModel.isMediaPlaying)
    #expect(viewModel.compactMediaAccessibilityLabel == "Paused: Slow Tide by Mira Okafor")

    mediaStore.update(.music, to: .stopped)
    #expect(viewModel.showsMediaOnCompactIsland)

    mediaStore.update(.music, to: .closed)
    #expect(!viewModel.showsMediaOnCompactIsland)
    #expect(viewModel.panelSize == viewModel.layout.quietSize)
}

@MainActor
@Test func artworkGivesTheWaveformAColourThatReadsOnBlack() throws {
    let mediaStore = MediaStore()
    let (viewModel, _) = makeViewModel(mediaStore: mediaStore)
    #expect(viewModel.mediaAccent == nil)

    let track = Track(
        title: "Slow Tide",
        artist: "Mira Okafor",
        player: .music,
        artwork: try Fixture.pngArtwork(side: 64)
    )
    mediaStore.update(.music, to: .playing(track))

    let accent = try #require(viewModel.mediaAccent)
    #expect(accent.red > accent.green && accent.green > accent.blue)
    #expect(max(accent.red, accent.green, accent.blue) >= 0.75)
}

@Test func darkArtworkIsLiftedAndBlackArtworkTurnsLightGrey() {
    let lifted = ArtworkAccent(red: 0.3, green: 0.15, blue: 0.0).liftedForDarkBackground()
    #expect(abs(lifted.red - 0.75) < 0.0001)
    #expect(abs(lifted.green - 0.375) < 0.0001)

    #expect(
        ArtworkAccent(red: 0, green: 0, blue: 0).liftedForDarkBackground()
            == ArtworkAccent(red: 0.75, green: 0.75, blue: 0.75)
    )
    let bright = ArtworkAccent(red: 0.9, green: 0.2, blue: 0.1)
    #expect(bright.liftedForDarkBackground() == bright)
}

@Test func quietIslandGrowsBesideTheNotchToFitTheMedia() {
    let notch = CGSize(width: 185, height: 32)
    let layout = IslandLayout(notchSize: notch)
    #expect(layout.quietSize(showsMedia: true).width == notch.width + 2 * IslandLayout.quietMediaSideWidth)
    #expect(layout.quietSize(showsMedia: true).width < layout.compactSize.width)
    #expect(IslandLayout(notchSize: nil).quietSize(showsMedia: true) == IslandLayout.quietMediaSizeWithoutNotch)
    #expect(layout.canvasSize.width >= layout.quietSize(showsMedia: true).width)
}
