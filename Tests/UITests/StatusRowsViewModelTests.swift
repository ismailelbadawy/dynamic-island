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
) -> (IslandViewModel, KeepMacAwake, ManualScheduler) {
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
        openSessionFromStatus: OpenSessionFromStatus(store: store, openTerminal: openTerminal),
        scheduler: scheduler
    )
    return (viewModel, keepMacAwake, scheduler)
}

@MainActor
@Test func aWaitingTicketKeepsMediaAndKeepAwakeUnderItButNotClaude() {
    let store = Fixture.storeWithStartedSessions()
    let (viewModel, _, _) = makeViewModel(store: store)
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
    let (viewModel, _, scheduler) = makeViewModel()
    viewModel.hoverChanged(true)
    viewModel.hoverChanged(false)
    scheduler.advance(by: IslandViewModel.collapseDelay)

    #expect(viewModel.presentation == .quiet)
    #expect(viewModel.statusRows.isEmpty)
}

@MainActor
@Test func mediaRowShowsTheTrackOrTheLastOneHeard() {
    let mediaStore = MediaStore()
    let (viewModel, _, _) = makeViewModel(mediaStore: mediaStore)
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
    let (viewModel, keepMacAwake, _) = makeViewModel(monitor: monitor)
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
@Test func closedIslandShowsTheKeepAwakeCupWhileTheMacIsKeptAwake() {
    let monitor = StubPowerAssertionMonitor()
    let (viewModel, keepMacAwake, _) = makeViewModel(monitor: monitor)
    #expect(!viewModel.showsKeepAwakeOnCompactIsland)

    viewModel.keepAwake(for: .oneHour)
    #expect(viewModel.showsKeepAwakeOnCompactIsland)
    #expect(viewModel.compactKeepAwakeAccessibilityLabel == "Keeping the Mac awake")

    keepMacAwake.turnOff()
    #expect(!viewModel.showsKeepAwakeOnCompactIsland)

    // Another app's hold shows up without a hover once the island asks macOS again.
    monitor.records = [
        PowerAssertionRecord(processID: 9, processName: "caffeinate", applicationName: nil, kind: .preventsSystemSleep)
    ]
    viewModel.refreshKeepAwakeHolders()
    #expect(viewModel.showsKeepAwakeOnCompactIsland)
    #expect(viewModel.compactKeepAwakeAccessibilityLabel == "Kept awake by caffeinate")

    monitor.records = []
    viewModel.refreshKeepAwakeHolders()
    #expect(!viewModel.showsKeepAwakeOnCompactIsland)
}

@MainActor
@Test func claudeRowWithOneSessionOpensIt() {
    let store = SessionBoardStore()
    store.update { $0.start(Fixture.docs) }
    let navigator = SpyTerminalNavigator()
    let (viewModel, _, _) = makeViewModel(store: store, navigator: navigator)
    #expect(viewModel.claudeSummary == "1 working")
    #expect(!viewModel.claudeRowOpensSessionList)

    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()

    #expect(navigator.shownSessions == [Fixture.docs.id])
    #expect(!viewModel.isHovering)
    #expect(!viewModel.showsSessionList)
}

@MainActor
@Test func claudeRowWithSeveralSessionsListsThemInsteadOfOpeningOne() {
    let store = Fixture.storeWithStartedSessions()
    let navigator = SpyTerminalNavigator()
    let (viewModel, _, _) = makeViewModel(store: store, navigator: navigator)
    store.update { $0.markFinished(Fixture.docs.id) }
    #expect(viewModel.claudeSummary == "2 working · 1 done")
    #expect(viewModel.claudeRowOpensSessionList)

    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()

    #expect(navigator.shownSessions.isEmpty)
    #expect(viewModel.isHovering)
    #expect(viewModel.showsSessionList)
    #expect(viewModel.presentation == .status)
    #expect(viewModel.panelSize == viewModel.layout.sessionListSize(rowCount: 3))
    #expect(viewModel.sessionListItems.map(\.id) == [Fixture.docs.id, Fixture.api.id, Fixture.web.id])
    #expect(viewModel.sessionListItems.map(\.detail) == ["Done", "Working", "Working"])
}

@MainActor
@Test func choosingASessionInTheListOpensThatSessionAndClosesTheIsland() {
    let store = Fixture.storeWithStartedSessions()
    let navigator = SpyTerminalNavigator()
    let (viewModel, _, _) = makeViewModel(store: store, navigator: navigator)
    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()

    viewModel.openSession(Fixture.web.id)

    #expect(navigator.shownSessions == [Fixture.web.id])
    #expect(!viewModel.isHovering)
    #expect(!viewModel.showsSessionList)
    viewModel.hoverChanged(true)
    #expect(!viewModel.showsSessionList)
}

@MainActor
@Test func theSessionListClosesWithBackOrWhenTheHoverEnds() {
    let (viewModel, _, scheduler) = makeViewModel()
    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()
    viewModel.closeSessionList()
    #expect(!viewModel.showsSessionList)
    #expect(viewModel.panelSize == viewModel.layout.statusSize(rowCount: 3))

    viewModel.openSessionFromStatusRow()
    viewModel.hoverChanged(false)
    scheduler.advance(by: IslandViewModel.collapseDelay)
    viewModel.hoverChanged(true)
    #expect(!viewModel.showsSessionList)
}

@MainActor
@Test func theSessionListPutsWaitingSessionsFirstWithWhatTheyAsk() {
    let store = Fixture.storeWithStartedSessions()
    let (viewModel, _, _) = makeViewModel(store: store)
    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()
    Fixture.ask(Fixture.apiQuestion, in: store)
    viewModel.snoozeFrontTicket()

    let first = viewModel.sessionListItems.first
    #expect(viewModel.showsSessionList)
    #expect(first?.id == Fixture.api.id)
    #expect(first?.activity == .waiting)
    #expect(first?.detail == "Should I add a database migration for the new users table, or alter the existing one?")
    #expect(first?.chip.isWaiting == true)
}

@MainActor
@Test func aTicketTakesOverFromTheSessionList() {
    let store = Fixture.storeWithStartedSessions()
    let (viewModel, _, _) = makeViewModel(store: store)
    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()

    Fixture.ask(Fixture.webQuestion, in: store)

    #expect(!viewModel.showsSessionList)
    #expect(viewModel.isExpanded)
}

@MainActor
@Test func theSessionListCountsSessionsItHasNoRoomFor() {
    let store = SessionBoardStore()
    store.update { board in
        for index in 0..<8 {
            board.start(
                Session(
                    id: SessionID("s\(index)"),
                    name: "s\(index)",
                    monogram: "S",
                    color: ChipColor(hex: 0x888888),
                    workingDirectory: "/tmp/s\(index)",
                    host: HostEnvironment(claudeCodeEntrypoint: "claude-vscode")
                )
            )
        }
    }
    let (viewModel, _, _) = makeViewModel(store: store)
    viewModel.hoverChanged(true)
    viewModel.openSessionFromStatusRow()

    #expect(viewModel.sessionListItems.count == IslandLayout.maximumSessionListRows)
    #expect(viewModel.sessionListSummary == "8 working · 2 more")
    #expect(viewModel.sessionListItems.allSatisfy { $0.source == .visualStudioCodeExtension })
}

@MainActor
@Test func claudeRowWithoutSessionsSaysSoAndOpensNothing() {
    let navigator = SpyTerminalNavigator()
    let (viewModel, _, _) = makeViewModel(store: SessionBoardStore(), navigator: navigator)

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
    let (viewModel, _, _) = makeViewModel(mediaStore: mediaStore)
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
    let (viewModel, _, _) = makeViewModel(store: SessionBoardStore(), mediaStore: mediaStore)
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
    let (viewModel, _, _) = makeViewModel(mediaStore: mediaStore)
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
