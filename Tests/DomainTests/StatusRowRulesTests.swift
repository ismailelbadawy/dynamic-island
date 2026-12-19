import Domain
import Testing

private let song = Track(title: "Slow Tide", artist: "Mira Okafor", player: .music)
private let podcast = Track(title: "Episode 12", artist: "Night Shift", player: .spotify)
private let cover = Artwork(imageData: [1, 2, 3])

// MARK: Media

@Test func noPlayerHeardMeansNothingPlayingWithoutALastTrack() {
    #expect(MediaBoard().status == .nothingPlaying(lastTrack: nil))
}

@Test func thePlayingPlayerWinsOverAPausedOne() {
    var board = MediaBoard()
    board.update(.music, to: .playing(song))
    board.update(.spotify, to: .paused(podcast))

    #expect(board.status == .playing(song))
}

@Test func theMostRecentlyStartedPlayerWinsWhenBothPlay() {
    var board = MediaBoard()
    board.update(.music, to: .playing(song))
    board.update(.spotify, to: .playing(podcast))

    #expect(board.status == .playing(podcast))
}

@Test func quittingEveryPlayerKeepsTheLastTrackForTheRow() {
    var board = MediaBoard()
    board.update(.music, to: .playing(song))
    board.update(.music, to: .closed)

    #expect(board.status == .nothingPlaying(lastTrack: song))
}

@Test func aPlayerThatStopsButKeepsRunningKeepsItsTrackAsPaused() {
    var board = MediaBoard()
    var withCover = song
    withCover.artwork = cover
    board.update(.music, to: .playing(withCover))
    board.update(.music, to: .stopped)

    #expect(board.status == .paused(withCover))
}

@Test func aStopBeforeAnyTrackStillMeansNothingPlaying() {
    var board = MediaBoard()
    board.update(.spotify, to: .stopped)

    #expect(board.status == .nothingPlaying(lastTrack: nil))
}

@Test func pausingKeepsThePausedTrackInFrontOfAQuitPlayer() {
    var board = MediaBoard()
    board.update(.spotify, to: .playing(podcast))
    board.update(.music, to: .playing(song))
    board.update(.music, to: .closed)
    board.update(.spotify, to: .paused(podcast))

    #expect(board.status == .paused(podcast))
}

@Test func pausingTheSameTrackKeepsItsArtwork() {
    var board = MediaBoard()
    var withCover = song
    withCover.artwork = cover
    board.update(.music, to: .playing(withCover))
    board.update(.music, to: .paused(song))

    #expect(board.status.track?.artwork == cover)
}

@Test func aNewTrackDoesNotInheritTheOldArtwork() {
    var board = MediaBoard()
    var withCover = song
    withCover.artwork = cover
    board.update(.music, to: .playing(withCover))
    let next = Track(title: "Low Light", artist: "Mira Okafor", player: .music)
    board.update(.music, to: .playing(next))

    #expect(board.status.track?.artwork == nil)
}

// MARK: Keep awake

@Test func timedHoldCountsDownAndNeverGoesNegative() {
    let start = ContinuousClock.now
    let hold = KeepAwakeHold(duration: .oneHour, startedAt: start)

    #expect(hold.remaining(at: start + .seconds(60 * 18)) == .seconds(60 * 42))
    #expect(hold.remaining(at: start + .seconds(60 * 90)) == .zero)
}

@Test func indefiniteHoldHasNoEnd() {
    let hold = KeepAwakeHold(duration: .indefinitely, startedAt: .now)

    #expect(hold.endsAt == nil)
    #expect(hold.remaining(at: .now) == nil)
}

@Test(arguments: [
    (
        PowerAssertionRecord(processID: 1, processName: "caffeinate", applicationName: nil, kind: .preventsSystemSleep),
        true
    ),
    (
        PowerAssertionRecord(
            processID: 2,
            processName: "Keynote",
            applicationName: "Keynote",
            kind: .preventsDisplaySleep
        ), true
    ),
    (
        PowerAssertionRecord(processID: 3, processName: "powerd", applicationName: nil, kind: .preventsSystemSleep),
        false
    ),
    (PowerAssertionRecord(processID: 4, processName: "Safari", applicationName: "Safari", kind: .other), false),
])
func onlyAppsAndCaffeinateCountAsKeepingTheMacAwake(record: PowerAssertionRecord, counts: Bool) {
    #expect(record.keepsMacAwakeForTheUser == counts)
}

// MARK: Claude

private func session(_ name: String) -> Session {
    Session(
        id: SessionID(name),
        name: name,
        monogram: String(name.prefix(1)).uppercased(),
        color: ChipColor(hex: 0x8F86E8),
        workingDirectory: "/tmp/\(name)",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
}

@Test func everySessionCountsOnceAsWorkingWaitingOrDone() {
    var board = SessionBoard()
    for name in ["api", "web", "docs", "cli"] {
        board.start(session(name))
    }
    board.ask(Question(id: QuestionID("q"), sessionID: SessionID("web"), text: "?", askedAt: .now))
    board.markFinished(SessionID("docs"))

    #expect(board.counts == SessionCounts(working: 2, waiting: 1, done: 1))
}

@Test func theClaudeRowOpensAWaitingSessionFirstThenADoneOneThenTheNewest() {
    var board = SessionBoard()
    #expect(board.sessionToOpen == nil)

    for name in ["api", "web", "docs"] {
        board.start(session(name))
    }
    #expect(board.sessionToOpen?.name == "docs")

    board.markFinished(SessionID("web"))
    #expect(board.sessionToOpen?.name == "web")

    board.ask(Question(id: QuestionID("q"), sessionID: SessionID("api"), text: "?", askedAt: .now))
    #expect(board.sessionToOpen?.name == "api")
}
