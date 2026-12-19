import Application
import Domain
import Testing

@MainActor
private struct AnnouncementScenario {
    let store = SessionBoardStore()
    let scheduler = ManualScheduler()
    let announcer: AnnounceNewQuestions

    init() {
        announcer = AnnounceNewQuestions(store: store, scheduler: scheduler)
        store.update { $0.start(Fixture.web) }
        store.update { $0.start(Fixture.api) }
    }

    func ask(_ question: Question) {
        store.update { $0.ask(question) }
    }
}

@MainActor
@Test func newQuestionIsAnnouncedForFourSeconds() {
    let scenario = AnnouncementScenario()

    scenario.ask(Fixture.webQuestion)
    #expect(scenario.announcer.announcement?.id == Fixture.webQuestion.id)

    scenario.scheduler.advance(by: .milliseconds(3_999))
    #expect(scenario.announcer.announcement != nil)

    scenario.scheduler.advance(by: .milliseconds(1))
    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func secondQuestionIsAnnouncedAgainAndGetsItsOwnFourSeconds() {
    let scenario = AnnouncementScenario()
    scenario.ask(Fixture.webQuestion)
    scenario.scheduler.advance(by: .seconds(4))

    scenario.ask(Fixture.apiQuestion)
    #expect(scenario.announcer.announcement?.id == Fixture.apiQuestion.id)

    scenario.scheduler.advance(by: .seconds(4))
    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func questionArrivingDuringABannerRestartsTheTimer() {
    let scenario = AnnouncementScenario()
    scenario.ask(Fixture.webQuestion)
    scenario.scheduler.advance(by: .seconds(2))

    scenario.ask(Fixture.apiQuestion)
    scenario.scheduler.advance(by: .seconds(3))

    #expect(scenario.announcer.announcement?.id == Fixture.apiQuestion.id)
    scenario.scheduler.advance(by: .seconds(1))
    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func unrelatedBoardChangesDoNotAnnounceAgain() {
    let scenario = AnnouncementScenario()
    scenario.ask(Fixture.webQuestion)
    scenario.scheduler.advance(by: .seconds(4))

    scenario.store.update { $0.snooze(Fixture.webQuestion.id, token: SnoozeToken(1)) }

    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func answeringTheAnnouncedQuestionEndsTheBannerEarly() {
    let scenario = AnnouncementScenario()
    scenario.ask(Fixture.webQuestion)

    scenario.store.update { $0.resolve(Fixture.webQuestion.id) }

    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func permissionMovingToTheTerminalIsNotAnnouncedAgain() {
    let scenario = AnnouncementScenario()
    let request = PermissionRequest(toolName: "Bash", detail: "npm test")
    scenario.ask(
        Question(
            id: QuestionID("web-2"),
            sessionID: Fixture.web.id,
            text: "Bash: npm test",
            askedAt: Fixture.start,
            kind: .permission(request, isAnswerableOnIsland: true)
        )
    )
    scenario.scheduler.advance(by: .seconds(4))

    scenario.store.update { $0.moveToTerminal(QuestionID("web-2")) }

    #expect(scenario.announcer.announcement == nil)
}

@MainActor
@Test func subscribersHearTheBannerStartAndEnd() {
    let scenario = AnnouncementScenario()
    var heard: [QuestionID?] = []
    scenario.announcer.subscribe { heard.append($0?.id) }

    scenario.ask(Fixture.webQuestion)
    scenario.scheduler.advance(by: .seconds(4))

    #expect(heard == [nil, Fixture.webQuestion.id, nil])
}

@MainActor
@Test func ticketReturningFromSnoozeIsNotAnnouncedAgain() {
    let scenario = AnnouncementScenario()
    scenario.ask(Fixture.webQuestion)
    scenario.scheduler.advance(by: .seconds(4))
    let snoozeTicket = SnoozeTicket(store: scenario.store, scheduler: scenario.scheduler)
    snoozeTicket.execute(Fixture.webQuestion.id)

    scenario.scheduler.advance(by: .seconds(60))

    #expect(scenario.store.board.ticketQueue.map(\.id) == [Fixture.webQuestion.id])
    #expect(scenario.announcer.announcement == nil)
}
