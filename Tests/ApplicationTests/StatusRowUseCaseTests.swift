import Application
import Domain
import Testing

private let song = Track(title: "Slow Tide", artist: "Mira Okafor", player: .music)

@MainActor
private struct KeepAwakeScenario {
    let preventer = StubSleepPreventer()
    let monitor = StubPowerAssertionMonitor()
    let scheduler = ManualScheduler()
    let start = ContinuousClock.now
    let keepMacAwake: KeepMacAwake

    init() {
        let scheduler = scheduler
        let start = start
        keepMacAwake = KeepMacAwake(
            preventer: preventer,
            monitor: monitor,
            scheduler: scheduler,
            now: { start + scheduler.now }
        )
    }
}

// MARK: Keep awake

@MainActor
@Test func turningOnForOneHourHoldsTheMacAwakeUntilTheHourIsUp() {
    let scenario = KeepAwakeScenario()

    scenario.keepMacAwake.turnOn(for: .oneHour)
    #expect(scenario.preventer.isPreventingSleep)
    #expect(scenario.keepMacAwake.status.hold?.duration == .oneHour)

    scenario.scheduler.advance(by: .seconds(60 * 59))
    #expect(scenario.keepMacAwake.status.isOn)

    scenario.scheduler.advance(by: .seconds(60))
    #expect(!scenario.keepMacAwake.status.isOn)
    #expect(!scenario.preventer.isPreventingSleep)
}

@MainActor
@Test func choosingAnotherPillRestartsTheTimer() {
    let scenario = KeepAwakeScenario()
    scenario.keepMacAwake.turnOn(for: .oneHour)
    scenario.scheduler.advance(by: .seconds(60 * 30))

    scenario.keepMacAwake.turnOn(for: .fourHours)
    scenario.scheduler.advance(by: .seconds(60 * 60))

    #expect(scenario.keepMacAwake.status.isOn)
    #expect(scenario.keepMacAwake.status.hold?.duration == .fourHours)
    #expect(
        scenario.keepMacAwake.status.hold?.remaining(at: scenario.start + scenario.scheduler.now)
            == .seconds(3 * 60 * 60)
    )
}

@MainActor
@Test func indefiniteHoldNeverExpires() {
    let scenario = KeepAwakeScenario()
    scenario.keepMacAwake.turnOn(for: .indefinitely)

    scenario.scheduler.advance(by: .seconds(24 * 60 * 60))

    #expect(scenario.keepMacAwake.status.isOn)
}

@MainActor
@Test func theSwitchTurnsOnWithTheLastUsedDuration() {
    let scenario = KeepAwakeScenario()
    #expect(scenario.keepMacAwake.status.preferredDuration == .oneHour)

    scenario.keepMacAwake.turnOn(for: .fourHours)
    scenario.keepMacAwake.toggle()
    #expect(!scenario.keepMacAwake.status.isOn)
    #expect(!scenario.preventer.isPreventingSleep)

    scenario.keepMacAwake.toggle()
    #expect(scenario.keepMacAwake.status.hold?.duration == .fourHours)
}

@MainActor
@Test func aRefusedAssertionLeavesTheSwitchOff() {
    let scenario = KeepAwakeScenario()
    scenario.preventer.grants = false

    scenario.keepMacAwake.turnOn(for: .oneHour)

    #expect(!scenario.keepMacAwake.status.isOn)
}

@MainActor
@Test func otherHoldersAreNamedOnceInOrderWithoutDaemons() {
    let scenario = KeepAwakeScenario()
    scenario.monitor.records = [
        PowerAssertionRecord(processID: 9, processName: "caffeinate", applicationName: nil, kind: .preventsSystemSleep),
        PowerAssertionRecord(processID: 3, processName: "powerd", applicationName: nil, kind: .preventsSystemSleep),
        PowerAssertionRecord(
            processID: 5,
            processName: "Keynote",
            applicationName: "Keynote",
            kind: .preventsDisplaySleep
        ),
        PowerAssertionRecord(
            processID: 5,
            processName: "Keynote",
            applicationName: "Keynote",
            kind: .preventsSystemSleep
        ),
    ]

    scenario.keepMacAwake.refreshOtherHolders()

    #expect(scenario.keepMacAwake.status.otherHolderNames == ["Keynote", "caffeinate"])
}

// MARK: Media

@MainActor
@Test func mediaControlsGoToThePlayerTheRowShows() {
    let store = MediaStore()
    let controller = SpyMediaPlayerController()
    let controlMedia = ControlMedia(store: store, controller: controller)
    store.update(.spotify, to: .paused(Track(title: "Ep", artist: "", player: .spotify)))

    controlMedia.execute(.nextTrack)

    #expect(controller.sent.map(\.1) == [.spotify])
    #expect(controller.sent.map(\.0) == [.nextTrack])
}

@MainActor
@Test func withNothingPlayingOnlyPlayResumesTheLastPlayer() {
    let store = MediaStore()
    let controller = SpyMediaPlayerController()
    let controlMedia = ControlMedia(store: store, controller: controller)
    store.update(.music, to: .playing(song))
    store.update(.music, to: .closed)

    controlMedia.execute(.nextTrack)
    controlMedia.execute(.togglePlayPause)

    #expect(controller.sent.map(\.0) == [.togglePlayPause])
    #expect(controller.sent.map(\.1) == [.music])
}

@MainActor
@Test func withNoPlayerEverHeardTheControlsDoNothing() {
    let controller = SpyMediaPlayerController()
    ControlMedia(store: MediaStore(), controller: controller).execute(.togglePlayPause)

    #expect(controller.sent.isEmpty)
}

@MainActor
@Test func mediaStoreTellsSubscribersOnlyWhenTheRowChanges() {
    let store = MediaStore()
    var received: [MediaStatus] = []
    store.subscribe { received.append($0) }

    store.update(.music, to: .playing(song))
    store.update(.music, to: .playing(song))
    store.update(.music, to: .paused(song))

    #expect(received == [.nothingPlaying(lastTrack: nil), .playing(song), .paused(song)])
}

// MARK: Claude

@MainActor
@Test func theClaudeRowOpensTheWaitingSessionsTerminal() {
    let store = SessionBoardStore()
    let navigator = SpyTerminalNavigator()
    store.update { board in
        board.start(Fixture.api)
        board.start(Fixture.web)
        board.ask(Fixture.webQuestion)
    }

    OpenSessionFromStatus(store: store, openTerminal: OpenTerminal(store: store, navigator: navigator)).execute()

    #expect(navigator.shownSessions == [Fixture.web.id])
}
