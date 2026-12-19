import Application
import CoreGraphics
import Domain
import Testing
import UI

@MainActor
private struct IslandScenario {
    let store = Fixture.storeWithStartedSessions()
    let navigator = SpyTerminalNavigator()
    let scheduler = ManualScheduler()
    let announcer: AnnounceNewQuestions
    let pendingPermissions: PendingPermissions
    let mediaStore = MediaStore()
    let mediaController = SpyMediaPlayerController()
    let preventer = StubSleepPreventer()
    let monitor = StubPowerAssertionMonitor()
    let keepMacAwake: KeepMacAwake
    let viewModel: IslandViewModel

    init() {
        announcer = AnnounceNewQuestions(store: store, scheduler: scheduler)
        pendingPermissions = PendingPermissions(scheduler: scheduler)
        let openTerminal = OpenTerminal(store: store, navigator: navigator)
        keepMacAwake = KeepMacAwake(preventer: preventer, monitor: monitor, scheduler: scheduler)
        viewModel = IslandViewModel(
            store: store,
            announceNewQuestions: announcer,
            snoozeTicket: SnoozeTicket(store: store, scheduler: scheduler),
            openTerminal: openTerminal,
            answerPermission: AnswerPermission(store: store, pendingPermissions: pendingPermissions),
            mediaStore: mediaStore,
            controlMedia: ControlMedia(store: mediaStore, controller: mediaController),
            keepMacAwake: keepMacAwake,
            openSessionFromStatus: OpenSessionFromStatus(store: store, openTerminal: openTerminal),
            scheduler: scheduler
        )
    }
}

@MainActor
@Test func calmIslandShowsAllChipsInStartOrderWithoutCounter() {
    let scenario = IslandScenario()

    #expect(scenario.viewModel.chips.map(\.monogram) == ["A", "W", "D"])
    #expect(scenario.viewModel.chips.allSatisfy { !$0.isWaiting })
    #expect(scenario.viewModel.waitingCountLabel == nil)
}

@MainActor
@Test func waitingSessionsGetRingsAndCounterWithoutReordering() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, Fixture.apiQuestion, in: scenario.store)

    #expect(scenario.viewModel.chips.map(\.monogram) == ["A", "W", "D"])
    #expect(scenario.viewModel.chips.map(\.isWaiting) == [true, true, false])
    #expect(scenario.viewModel.waitingCountLabel == "2 wait")
}

@MainActor
@Test func hoverShowsTheLongestWaitingTicketWithNextInLine() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.apiQuestion, Fixture.webQuestion, in: scenario.store)

    scenario.viewModel.hoverChanged(true)

    #expect(scenario.viewModel.isExpanded)
    #expect(scenario.viewModel.frontTicket?.question == Fixture.webQuestion)
    #expect(scenario.viewModel.frontTicket?.nextInLine == Fixture.api)
    #expect(
        scenario.viewModel.panelSize == scenario.viewModel.layout.ticketSize(hasNextInLine: true, statusRowCount: 2)
    )
}

@MainActor
@Test func singleTicketHasNoNextInLine() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)

    scenario.viewModel.hoverChanged(true)

    #expect(scenario.viewModel.frontTicket?.nextInLine == nil)
    #expect(
        scenario.viewModel.panelSize == scenario.viewModel.layout.ticketSize(hasNextInLine: false, statusRowCount: 2)
    )
}

@MainActor
@Test func hoverWithNothingWaitingOpensTheThreeStatusRows() {
    let scenario = IslandScenario()

    scenario.viewModel.hoverChanged(true)

    #expect(!scenario.viewModel.isExpanded)
    #expect(scenario.viewModel.presentation == .status)
    #expect(scenario.viewModel.statusRows == [.media, .keepAwake, .claude])
    #expect(scenario.viewModel.panelSize == scenario.viewModel.layout.statusSize(rowCount: 3))
}

@MainActor
@Test func mouseLeavingCollapsesTheIsland() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.scheduler.advance(by: .seconds(4))
    scenario.viewModel.hoverChanged(true)

    scenario.viewModel.hoverChanged(false)
    scenario.scheduler.advance(by: IslandViewModel.collapseDelay)

    #expect(!scenario.viewModel.isExpanded)
    #expect(scenario.viewModel.panelSize == scenario.viewModel.layout.compactSize)
}

@MainActor
@Test func islandWaitsABeatAfterTheMouseLeavesBeforeCollapsing() {
    let scenario = IslandScenario()
    scenario.viewModel.hoverChanged(true)

    scenario.viewModel.hoverChanged(false)
    scenario.scheduler.advance(by: IslandViewModel.collapseDelay - .milliseconds(1))
    #expect(scenario.viewModel.isShowingHoveredContent)

    scenario.scheduler.advance(by: .milliseconds(1))
    #expect(!scenario.viewModel.isShowingHoveredContent)
}

@MainActor
@Test func returningWithinTheDelayKeepsTheIslandOpen() {
    let scenario = IslandScenario()
    scenario.viewModel.hoverChanged(true)

    scenario.viewModel.hoverChanged(false)
    scenario.scheduler.advance(by: .milliseconds(200))
    scenario.viewModel.hoverChanged(true)
    scenario.scheduler.advance(by: .seconds(1))

    #expect(scenario.viewModel.isShowingHoveredContent)
}

@MainActor
@Test func openTerminalShowsTheFrontSessionAndCollapses() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, Fixture.apiQuestion, in: scenario.store)
    scenario.viewModel.hoverChanged(true)

    scenario.viewModel.openFrontTicketTerminal()

    #expect(scenario.navigator.shownSessions == [Fixture.web.id])
    #expect(!scenario.viewModel.isExpanded)
    #expect(scenario.viewModel.waitingCount == 2)
}

@MainActor
@Test func snoozeMovesTheNextTicketToTheFront() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, Fixture.apiQuestion, in: scenario.store)
    scenario.viewModel.hoverChanged(true)

    scenario.viewModel.snoozeFrontTicket()

    #expect(scenario.viewModel.frontTicket?.question == Fixture.apiQuestion)
    #expect(scenario.viewModel.frontTicket?.nextInLine == nil)
    #expect(scenario.viewModel.chips.map(\.isWaiting) == [true, false, false])
    #expect(scenario.viewModel.isExpanded)
}

@MainActor
@Test func answeringTheLastQuestionReturnsToCalmChips() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.viewModel.hoverChanged(true)

    scenario.store.update { $0.resolve(Fixture.webQuestion.id) }

    #expect(scenario.viewModel.frontTicket == nil)
    #expect(!scenario.viewModel.isExpanded)
    #expect(scenario.viewModel.waitingCountLabel == nil)
}

@MainActor
@Test func waitingLabelCountsFromWhenTheQuestionWasAsked() throws {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    let ticket = try #require(scenario.viewModel.frontTicket)

    let label = scenario.viewModel.waitingLabel(for: ticket, at: Fixture.webQuestion.askedAt + .seconds(21))

    #expect(label == "waiting 0:21")
}

@MainActor
@Test func arrivingQuestionShowsAShortBannerThenCollapsesAfterFourSeconds() {
    let scenario = IslandScenario()

    Fixture.ask(Fixture.webQuestion, in: scenario.store)

    let expectedBanner = IslandViewModel.Banner(session: Fixture.web, questionFirstLine: Fixture.webQuestion.text)
    #expect(scenario.viewModel.presentation == .banner(expectedBanner))
    #expect(scenario.viewModel.panelSize == scenario.viewModel.layout.bannerSize)

    scenario.scheduler.advance(by: .seconds(4))

    #expect(scenario.viewModel.presentation == .compact)
    #expect(scenario.viewModel.waitingCountLabel == "1 wait")
}

@MainActor
@Test func everyNewQuestionShowsItsOwnBanner() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.scheduler.advance(by: .seconds(4))

    Fixture.ask(Fixture.apiQuestion, in: scenario.store)

    guard case .banner(let banner) = scenario.viewModel.presentation else {
        Issue.record("Expected a banner for the second question")
        return
    }
    #expect(banner.session == Fixture.api)
}

@MainActor
@Test func bannerShowsOnlyTheFirstLineOfTheQuestion() {
    let scenario = IslandScenario()
    let twoLineQuestion = Question(
        id: QuestionID("web-2"),
        sessionID: Fixture.web.id,
        text: "Pick a provider.\nOAuth or magic link?",
        askedAt: Fixture.start
    )

    Fixture.ask(twoLineQuestion, in: scenario.store)

    #expect(
        scenario.viewModel.presentation
            == .banner(IslandViewModel.Banner(session: Fixture.web, questionFirstLine: "Pick a provider."))
    )
}

@MainActor
@Test func hoverOverridesTheBannerWithTheFullTicket() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)

    scenario.viewModel.hoverChanged(true)

    #expect(scenario.viewModel.isExpanded)
    #expect(
        scenario.viewModel.panelSize == scenario.viewModel.layout.ticketSize(hasNextInLine: false, statusRowCount: 2)
    )
}

@MainActor
@Test func leavingBeforeTheBannerEndsReturnsToTheBanner() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.viewModel.hoverChanged(true)

    scenario.viewModel.hoverChanged(false)
    scenario.scheduler.advance(by: IslandViewModel.collapseDelay)

    #expect(scenario.viewModel.panelSize == scenario.viewModel.layout.bannerSize)
}

@MainActor
@Test func snoozedTicketComesBackAfterOneMinuteWithItsOriginalWaitingTime() throws {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, Fixture.apiQuestion, in: scenario.store)
    scenario.scheduler.advance(by: .seconds(4))
    scenario.viewModel.snoozeFrontTicket()
    #expect(scenario.viewModel.waitingCountLabel == "1 wait")

    scenario.scheduler.advance(by: .seconds(60))

    let ticket = try #require(scenario.viewModel.frontTicket)
    #expect(ticket.question.id == Fixture.webQuestion.id)
    #expect(ticket.nextInLine == Fixture.api)
    #expect(scenario.viewModel.waitingCountLabel == "2 wait")
    #expect(scenario.viewModel.presentation == .compact)
    #expect(
        scenario.viewModel.waitingLabel(for: ticket, at: Fixture.webQuestion.askedAt + .seconds(75))
            == "waiting 1:15"
    )
}

@MainActor
@Test func panelSizeChangesAreReportedOnceEachAndSynchronously() {
    let scenario = IslandScenario()
    var reported: [CGSize] = []
    scenario.viewModel.onPanelSizeChange = { reported.append($0) }

    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.viewModel.hoverChanged(true)
    scenario.viewModel.hoverChanged(true)
    scenario.viewModel.hoverChanged(false)
    scenario.scheduler.advance(by: IslandViewModel.collapseDelay)
    scenario.scheduler.advance(by: .seconds(4))

    let layout = scenario.viewModel.layout
    #expect(
        reported == [
            layout.bannerSize, layout.ticketSize(hasNextInLine: false, statusRowCount: 2), layout.bannerSize,
            layout.compactSize,
        ]
    )
}

@MainActor
@Test func notchUpdatesTheLayout() {
    let scenario = IslandScenario()

    scenario.viewModel.updateNotchSize(CGSize(width: 185, height: 32))
    #expect(scenario.viewModel.panelSize == CGSize(width: 185 + 2 * IslandLayout.quietSideWidth, height: 32))

    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.scheduler.advance(by: .seconds(4))
    #expect(scenario.viewModel.panelSize == CGSize(width: 185 + 2 * IslandLayout.compactSideWidth, height: 32))
}

@MainActor
@Test func quietStateShowsTheWorkingSessionCountInsteadOfChips() {
    let scenario = IslandScenario()

    #expect(scenario.viewModel.presentation == .quiet)
    #expect(scenario.viewModel.workingSessionCountLabel == "3")
    #expect(scenario.viewModel.waitingCountLabel == nil)
}

@MainActor
@Test func chipsAppearOnlyWhileAQuestionWaits() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.scheduler.advance(by: .seconds(4))
    #expect(scenario.viewModel.presentation == .compact)

    scenario.store.update { $0.resolve(Fixture.webQuestion.id) }

    #expect(scenario.viewModel.presentation == .quiet)
    #expect(scenario.viewModel.panelSize == scenario.viewModel.layout.quietSize)
}

@MainActor
@Test func snoozingTheOnlyWaitingTicketReturnsToQuiet() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)
    scenario.scheduler.advance(by: .seconds(4))

    scenario.viewModel.snoozeFrontTicket()

    #expect(scenario.viewModel.presentation == .quiet)
}

// MARK: - Claude Code tickets

private let bashRequest = PermissionRequest(toolName: "Bash", detail: "npm test")

@MainActor
@Test func heldPermissionCanBeAllowedFromTheTicket() async throws {
    let scenario = IslandScenario()
    let handler = HandleHookEvent(store: scenario.store, pendingPermissions: scenario.pendingPermissions)
    let request = Task {
        await handler.handle(
            HookEvent(
                sessionID: Fixture.web.id,
                workingDirectory: Fixture.web.workingDirectory,
                host: Fixture.web.host,
                kind: .permissionRequested(bashRequest)
            )
        )
    }
    for _ in 0..<1_000 where scenario.pendingPermissions.waitingQuestionIDs.isEmpty {
        await Task.yield()
    }
    scenario.viewModel.hoverChanged(true)
    let ticket = try #require(scenario.viewModel.frontTicket)
    #expect(ticket.question.isAnswerableOnIsland)

    scenario.viewModel.allowFrontTicket()

    #expect(await request.value == .permission(.allow))
    #expect(scenario.viewModel.frontTicket == nil)
}

@MainActor
@Test func multipleChoiceTicketShowsItsOptionsAndIsTaller() {
    let scenario = IslandScenario()
    let question = Question(
        id: QuestionID("web-choice"),
        sessionID: Fixture.web.id,
        text: "Should greet() say \"Hi\" or \"Hello\"?",
        askedAt: Fixture.start,
        kind: .choice(options: ["Hi", "Hello"])
    )
    Fixture.ask(question, in: scenario.store)

    scenario.viewModel.hoverChanged(true)

    #expect(scenario.viewModel.frontTicket?.options == ["Hi", "Hello"])
    #expect(
        scenario.viewModel.panelSize
            == scenario.viewModel.layout.ticketSize(hasNextInLine: false, hasOptions: true, statusRowCount: 2)
    )
}

@MainActor
@Test func allowDoesNothingForATicketThatIsNotAPermission() {
    let scenario = IslandScenario()
    Fixture.ask(Fixture.webQuestion, in: scenario.store)

    scenario.viewModel.allowFrontTicket()

    #expect(scenario.viewModel.frontTicket?.question == Fixture.webQuestion)
}

@MainActor
@Test func finishedSessionGetsAQuietMarkOnItsChip() {
    let scenario = IslandScenario()

    scenario.store.update { $0.markFinished(Fixture.web.id) }

    #expect(scenario.viewModel.chips.map(\.isFinished) == [false, true, false])
    #expect(scenario.viewModel.presentation == .quiet)
}
