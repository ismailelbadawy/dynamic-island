import Application
import Domain
import Testing

private let terminalHost = HostEnvironment(termProgram: "Apple_Terminal", claudeCodeEntrypoint: "cli")

private func event(_ kind: HookEvent.Kind, session: String = "s-1", cwd: String = "/Users/me/Dev/web") -> HookEvent {
    HookEvent(sessionID: SessionID(session), workingDirectory: cwd, host: terminalHost, kind: kind)
}

private let bashRequest = PermissionRequest(toolName: "Bash", detail: "rm -rf node_modules")

@MainActor
private struct HookScenario {
    let store = SessionBoardStore()
    let scheduler = ManualScheduler()
    let pendingPermissions: PendingPermissions
    let handler: HandleHookEvent
    let announcer: AnnounceNewQuestions

    init() {
        pendingPermissions = PendingPermissions(scheduler: scheduler)
        handler = HandleHookEvent(store: store, pendingPermissions: pendingPermissions, now: { Fixture.start })
        announcer = AnnounceNewQuestions(store: store, scheduler: scheduler)
    }

    var answerPermission: AnswerPermission {
        AnswerPermission(store: store, pendingPermissions: pendingPermissions)
    }

    var questions: [Question] { store.board.questions }

    @discardableResult
    func send(_ hookEvent: HookEvent) async -> HookReply {
        await handler.handle(hookEvent)
    }

    /// Starts a permission request that stays open, and returns once its ticket is on the board.
    func startPermissionRequest(session: String = "s-1") async -> Task<HookReply, Never> {
        let handler = handler
        let heldBefore = pendingPermissions.waitingQuestionIDs.count
        let task = Task { await handler.handle(event(.permissionRequested(bashRequest), session: session)) }
        for _ in 0..<1_000 where pendingPermissions.waitingQuestionIDs.count == heldBefore {
            await Task.yield()
        }
        return task
    }
}

// MARK: - Sessions

@MainActor
@Test func sessionStartAddsASessionNamedAfterItsFolder() async {
    let scenario = HookScenario()

    let reply = await scenario.send(event(.sessionStarted, cwd: "/Users/me/Dev/dynamic-island"))

    #expect(reply == .noDecision)
    let session = scenario.store.board.sessions.first
    #expect(session?.name == "dynamic-island")
    #expect(session?.monogram == "D")
    #expect(session?.host == terminalHost)
}

@MainActor
@Test func sessionEndRemovesTheSession() async {
    let scenario = HookScenario()
    await scenario.send(event(.sessionStarted))

    await scenario.send(event(.sessionEnded))

    #expect(scenario.store.board.sessions.isEmpty)
}

@MainActor
@Test func sessionEndForAnUnknownSessionDoesNotAddIt() async {
    let scenario = HookScenario()

    await scenario.send(event(.sessionEnded))

    #expect(scenario.store.board.sessions.isEmpty)
}

@MainActor
@Test(arguments: [
    HookEvent.Kind.promptSubmitted,
    .toolUseStarting,
    .stopped(lastAssistantMessage: "Done."),
    .notified(.permissionPrompt, message: "Claude needs your permission to use Bash"),
    .choiceQuestionAsked(ChoiceQuestion(text: "Hi or Hello?", options: ["Hi", "Hello"])),
])
func anyEventFromAnUnknownSessionAddsItFromItsFolder(kind: HookEvent.Kind) async {
    let scenario = HookScenario()

    await scenario.send(event(kind, session: "late", cwd: "/Users/me/Dev/api"))

    #expect(scenario.store.board.sessions.map(\.id) == [SessionID("late")])
    #expect(scenario.store.board.sessions.first?.name == "api")
}

@MainActor
@Test func unhandledEventsChangeNothing() async {
    let scenario = HookScenario()

    let reply = await scenario.send(event(.unhandled("PostToolUse")))

    #expect(reply == .noDecision)
    #expect(scenario.store.board.sessions.isEmpty)
}

// MARK: - Stop

@Test(arguments: [
    ("Should greet() say \"Hi\" or \"Hello\"?", true),
    ("Which one do you want?  \n\n", true),
    ("I've finished the refactor.", false),
    ("Is this a question? No.", false),
    ("", false),
])
func stopCountsAsAQuestionOnlyWhenTheTrimmedMessageEndsWithAQuestionMark(message: String, isQuestion: Bool) {
    #expect(HandleHookEvent.endsWithQuestion(message) == isQuestion)
}

@Test func stopWithoutAMessageIsNotAQuestion() {
    #expect(!HandleHookEvent.endsWithQuestion(nil))
}

@MainActor
@Test func stopEndingWithAQuestionAsksItWithABanner() async {
    let scenario = HookScenario()
    await scenario.send(event(.sessionStarted))

    await scenario.send(event(.stopped(lastAssistantMessage: "Hi or Hello?\n")))

    #expect(scenario.questions.map(\.text) == ["Hi or Hello?"])
    #expect(scenario.questions.first?.kind == .message)
    #expect(scenario.announcer.announcement?.text == "Hi or Hello?")
    #expect(!scenario.store.board.isFinished(SessionID("s-1")))
}

@MainActor
@Test func stopWithoutAQuestionMarksTheSessionFinishedQuietly() async {
    let scenario = HookScenario()
    await scenario.send(event(.sessionStarted))

    await scenario.send(event(.stopped(lastAssistantMessage: "All tests pass.")))

    #expect(scenario.questions.isEmpty)
    #expect(scenario.store.board.isFinished(SessionID("s-1")))
    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func stopReplacesAnOlderQuestionOfTheSameSession() async {
    let scenario = HookScenario()
    await scenario.send(event(.stopped(lastAssistantMessage: "First?")))

    await scenario.send(event(.stopped(lastAssistantMessage: "Second?")))

    #expect(scenario.questions.map(\.text) == ["Second?"])
}

// MARK: - Clearing

@MainActor
@Test(arguments: [HookEvent.Kind.promptSubmitted, .toolUseStarting])
func workingAgainClearsTheQuestionAndTheFinishedMark(kind: HookEvent.Kind) async {
    let scenario = HookScenario()
    await scenario.send(event(.stopped(lastAssistantMessage: "Hi or Hello?"), session: "asks"))
    await scenario.send(event(.stopped(lastAssistantMessage: "Done."), session: "done"))

    let firstReply = await scenario.send(event(kind, session: "asks"))
    let secondReply = await scenario.send(event(kind, session: "done"))

    #expect(firstReply == .noDecision)
    #expect(secondReply == .noDecision)
    #expect(scenario.questions.isEmpty)
    #expect(scenario.store.board.finishedSessionIDs.isEmpty)
}

@MainActor
@Test func clearingOneSessionLeavesOtherSessionsWaiting() async {
    let scenario = HookScenario()
    await scenario.send(event(.stopped(lastAssistantMessage: "A?"), session: "a"))
    await scenario.send(event(.stopped(lastAssistantMessage: "B?"), session: "b"))

    await scenario.send(event(.promptSubmitted, session: "a"))

    #expect(scenario.questions.map(\.text) == ["B?"])
}

// MARK: - Notification

@MainActor
@Test func waitingNotificationAsksItsMessage() async {
    let scenario = HookScenario()

    await scenario.send(event(.notified(.permissionPrompt, message: "Claude needs your permission to use Bash")))

    #expect(scenario.questions.map(\.text) == ["Claude needs your permission to use Bash"])
    #expect(scenario.announcer.announcement != nil)
}

@MainActor
@Test func notificationDoesNotDuplicateATicketTheSessionAlreadyHas() async {
    let scenario = HookScenario()
    await scenario.send(event(.stopped(lastAssistantMessage: "Hi or Hello?")))

    await scenario.send(event(.notified(.permissionPrompt, message: "Claude needs your permission")))

    #expect(scenario.questions.map(\.text) == ["Hi or Hello?"])
}

@MainActor
@Test func idlePromptLeavesAFinishedSessionQuiet() async {
    let scenario = HookScenario()
    await scenario.send(event(.stopped(lastAssistantMessage: "All tests pass.")))

    await scenario.send(event(.notified(.idlePrompt, message: "Claude is waiting for your input")))

    #expect(scenario.questions.isEmpty)
    #expect(scenario.store.board.isFinished(SessionID("s-1")))
    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func notificationDoesNotDuplicateASnoozedTicket() async {
    let scenario = HookScenario()
    await scenario.send(event(.stopped(lastAssistantMessage: "Hi or Hello?")))
    let questionID = scenario.questions[0].id
    SnoozeTicket(store: scenario.store, scheduler: scenario.scheduler).execute(questionID)

    await scenario.send(event(.notified(.permissionPrompt, message: "Claude needs your permission")))

    #expect(scenario.questions.map(\.id) == [questionID])
}

@MainActor
@Test func otherNotificationsAreIgnored() async {
    let scenario = HookScenario()
    await scenario.send(event(.sessionStarted))

    await scenario.send(event(.notified(.other("auth_success"), message: "Signed in")))

    #expect(scenario.questions.isEmpty)
}

// MARK: - AskUserQuestion

@MainActor
@Test func multipleChoiceQuestionIsShownReadOnlyAndAnsweredAtOnce() async {
    let scenario = HookScenario()
    let choice = ChoiceQuestion(text: "Should greet() say \"Hi\" or \"Hello\"?", options: ["Hi", "Hello"])

    let reply = await scenario.send(event(.choiceQuestionAsked(choice)))

    #expect(reply == .noDecision)
    #expect(scenario.questions.first?.text == choice.text)
    #expect(scenario.questions.first?.kind == .choice(options: ["Hi", "Hello"]))
    #expect(scenario.questions.first?.isAnswerableOnIsland == false)
    #expect(scenario.pendingPermissions.waitingQuestionIDs.isEmpty)
}

// MARK: - Permission hold

@MainActor
@Test func permissionRequestWaitsForAllowOnTheIsland() async throws {
    let scenario = HookScenario()
    let request = await scenario.startPermissionRequest()
    let question = try #require(scenario.questions.first)
    #expect(question.kind == .permission(bashRequest, isAnswerableOnIsland: true))
    #expect(question.text == "Bash: rm -rf node_modules")
    #expect(scenario.announcer.announcement?.id == question.id)

    #expect(scenario.answerPermission.execute(question.id, decision: .allow))

    #expect(await request.value == .permission(.allow))
    #expect(scenario.questions.isEmpty)
}

@MainActor
@Test func permissionRequestCanBeDenied() async throws {
    let scenario = HookScenario()
    let request = await scenario.startPermissionRequest()
    let question = try #require(scenario.questions.first)

    scenario.answerPermission.execute(question.id, decision: .deny)

    #expect(await request.value == .permission(.deny))
}

@MainActor
@Test func unansweredPermissionFallsBackToTheTerminalAfterThirtySeconds() async throws {
    let scenario = HookScenario()
    let request = await scenario.startPermissionRequest()
    let question = try #require(scenario.questions.first)

    scenario.scheduler.advance(by: .seconds(29))
    #expect(scenario.pendingPermissions.waitingQuestionIDs == [question.id])
    scenario.scheduler.advance(by: .seconds(1))

    #expect(await request.value == .noDecision)
    let moved = try #require(scenario.questions.first)
    #expect(moved.id == question.id)
    #expect(moved.kind == .permission(bashRequest, isAnswerableOnIsland: false))
    #expect(!scenario.answerPermission.execute(question.id, decision: .allow))
}

@MainActor
@Test(arguments: [HookEvent.Kind.promptSubmitted, .toolUseStarting, .sessionEnded])
func movingOnReleasesAHeldPermissionWithoutADecision(kind: HookEvent.Kind) async {
    let scenario = HookScenario()
    let request = await scenario.startPermissionRequest()

    await scenario.send(event(kind))

    #expect(await request.value == .noDecision)
    #expect(scenario.questions.isEmpty)
    #expect(scenario.pendingPermissions.waitingQuestionIDs.isEmpty)
}

@MainActor
@Test func answeringAfterTheHoldEndedChangesNothing() async throws {
    let scenario = HookScenario()
    let request = await scenario.startPermissionRequest()
    let question = try #require(scenario.questions.first)
    await scenario.send(event(.promptSubmitted))
    _ = await request.value

    #expect(!scenario.answerPermission.execute(question.id, decision: .allow))
}

@MainActor
@Test func holdsOfDifferentSessionsAreIndependent() async throws {
    let scenario = HookScenario()
    let first = await scenario.startPermissionRequest(session: "a")
    let second = await scenario.startPermissionRequest(session: "b")
    let secondQuestion = try #require(scenario.store.board.questions(askedBy: SessionID("b")).first)

    scenario.answerPermission.execute(secondQuestion.id, decision: .deny)
    #expect(await second.value == .permission(.deny))

    scenario.scheduler.advance(by: .seconds(30))
    #expect(await first.value == .noDecision)
}
