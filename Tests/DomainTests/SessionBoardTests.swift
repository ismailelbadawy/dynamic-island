import Domain
import Testing

private let start = ContinuousClock.now

private func session(_ name: String) -> Session {
    Session(
        id: SessionID(name),
        name: name,
        monogram: String(name.prefix(1)).uppercased(),
        color: ChipColor(hex: 0x8F86E8),
        workingDirectory: "/Users/me/Dev/\(name)",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
}

private let api = session("api")
private let web = session("web")

private func question(
    _ id: String,
    from session: Session,
    after seconds: Int,
    kind: QuestionKind = .message
) -> Question {
    Question(
        id: QuestionID(id),
        sessionID: session.id,
        text: "Question \(id)?",
        askedAt: start + .seconds(seconds),
        kind: kind
    )
}

private func boardWithBothSessions() -> SessionBoard {
    var board = SessionBoard()
    board.start(api)
    board.start(web)
    return board
}

@Test func sessionsKeepTheirStartOrderAndAreNotDuplicated() {
    var board = boardWithBothSessions()
    board.start(api)

    #expect(board.sessions.map(\.id) == [api.id, web.id])
}

@Test func endingASessionRemovesItAndItsQuestions() {
    var board = boardWithBothSessions()
    board.ask(question("web-1", from: web, after: 10))
    board.markFinished(web.id)

    board.end(web.id)

    #expect(board.sessions.map(\.id) == [api.id])
    #expect(board.questions.isEmpty)
    #expect(!board.isFinished(web.id))
}

@Test func ticketQueuePutsTheLongestWaitingQuestionFirst() {
    var board = boardWithBothSessions()
    board.ask(question("api-1", from: api, after: 25))
    board.ask(question("web-1", from: web, after: 10))

    #expect(board.ticketQueue.map(\.id) == [QuestionID("web-1"), QuestionID("api-1")])
}

@Test func resolvedQuestionLeavesTheBoard() {
    var board = boardWithBothSessions()
    board.ask(question("web-1", from: web, after: 10))

    board.resolve(QuestionID("web-1"))

    #expect(board.ticketQueue.isEmpty)
    #expect(board.questions(askedBy: web.id).isEmpty)
}

@Test func resumingWorkClearsTheSessionsQuestionsAndFinishedMarkOnly() {
    var board = boardWithBothSessions()
    board.ask(question("web-1", from: web, after: 10))
    board.ask(question("api-1", from: api, after: 12))
    board.markFinished(web.id)

    board.resumeWork(of: web.id)

    #expect(board.questions.map(\.id) == [QuestionID("api-1")])
    #expect(!board.isFinished(web.id))
}

@Test func askingAQuestionReplacesTheFinishedMark() {
    var board = boardWithBothSessions()
    board.markFinished(web.id)

    board.ask(question("web-1", from: web, after: 10))

    #expect(!board.isFinished(web.id))
}

@Test func unknownSessionCannotBeMarkedFinished() {
    var board = SessionBoard()

    board.markFinished(web.id)

    #expect(board.finishedSessionIDs.isEmpty)
}

@Test func movingAPermissionToTheTerminalKeepsItsPlaceAndSnooze() {
    var board = boardWithBothSessions()
    let request = PermissionRequest(toolName: "Bash", detail: "npm test")
    board.ask(question("web-1", from: web, after: 10, kind: .permission(request, isAnswerableOnIsland: true)))
    board.ask(question("api-1", from: api, after: 20))
    board.snooze(QuestionID("web-1"), token: SnoozeToken(1))

    board.moveToTerminal(QuestionID("web-1"))
    board.endSnooze(QuestionID("web-1"), token: SnoozeToken(1))

    #expect(board.ticketQueue.map(\.id) == [QuestionID("web-1"), QuestionID("api-1")])
    #expect(board.ticketQueue.first?.kind == .permission(request, isAnswerableOnIsland: false))
    #expect(board.ticketQueue.first?.isAnswerableOnIsland == false)
}

@Test func onlyPermissionsCanBeAnsweredOnTheIsland() {
    let request = PermissionRequest(toolName: "Bash", detail: "ls")

    #expect(
        question("1", from: web, after: 0, kind: .permission(request, isAnswerableOnIsland: true)).isAnswerableOnIsland
    )
    #expect(!question("2", from: web, after: 0, kind: .choice(options: ["Hi", "Hello"])).isAnswerableOnIsland)
    #expect(!question("3", from: web, after: 0).isAnswerableOnIsland)
}

@Test func snoozedQuestionLeavesTheIslandButKeepsTheSessionWaiting() {
    var board = boardWithBothSessions()
    board.ask(question("web-1", from: web, after: 10))

    board.snooze(QuestionID("web-1"), token: SnoozeToken(1))

    #expect(board.ticketQueue.isEmpty)
    #expect(!board.hasTicket(for: web.id))
    #expect(board.questions(askedBy: web.id).map(\.id) == [QuestionID("web-1")])
}

@Test func questionFromAnUnknownSessionIsIgnored() {
    var board = SessionBoard()
    board.ask(question("web-1", from: web, after: 10))

    #expect(board.questions.isEmpty)
}

@Test func waitingDurationIsTimeSinceAskedAndNeverNegative() {
    let asked = question("web-1", from: web, after: 10)

    #expect(asked.waitingDuration(at: start + .seconds(31)) == .seconds(21))
    #expect(asked.waitingDuration(at: start) == .zero)
}

@Test func chipColorReadsHexChannels() {
    #expect(ChipColor(hex: 0x4C9EFF) == ChipColor(red: 0x4C, green: 0x9E, blue: 0xFF))
}

@Test func endedSnoozeReturnsTheTicketToItsOriginalPlace() {
    var board = boardWithBothSessions()
    board.ask(question("web-1", from: web, after: 10))
    board.ask(question("api-1", from: api, after: 25))
    board.snooze(QuestionID("web-1"), token: SnoozeToken(1))

    board.endSnooze(QuestionID("web-1"), token: SnoozeToken(1))

    #expect(board.ticketQueue.map(\.id) == [QuestionID("web-1"), QuestionID("api-1")])
    #expect(board.ticketQueue.first?.askedAt == start + .seconds(10))
}

@Test func endingAnOlderSnoozeDoesNotCutANewerOneShort() {
    var board = boardWithBothSessions()
    board.ask(question("web-1", from: web, after: 10))
    board.snooze(QuestionID("web-1"), token: SnoozeToken(1))
    board.snooze(QuestionID("web-1"), token: SnoozeToken(2))

    board.endSnooze(QuestionID("web-1"), token: SnoozeToken(1))

    #expect(board.ticketQueue.isEmpty)
}
