import Application
import Domain
import Testing

@MainActor
private func storeWithWaitingWebQuestion() -> SessionBoardStore {
    let store = SessionBoardStore()
    store.update {
        $0.start(Fixture.web)
        $0.ask(Fixture.webQuestion)
    }
    return store
}

@MainActor
@Test func storeNotifiesSubscribersImmediatelyAndOnChange() {
    let store = SessionBoardStore()
    var received: [SessionBoard] = []
    store.subscribe { received.append($0) }

    store.update { $0.start(Fixture.web) }
    store.update { $0.start(Fixture.web) }

    #expect(received.count == 2)
    #expect(received.last?.sessions == [Fixture.web])
}

@MainActor
@Test func snoozeTicketTakesTheQuestionOffTheIslandForOneMinute() {
    let store = storeWithWaitingWebQuestion()
    let scheduler = ManualScheduler()
    let snoozeTicket = SnoozeTicket(store: store, scheduler: scheduler)

    snoozeTicket.execute(Fixture.webQuestion.id)

    #expect(store.board.ticketQueue.isEmpty)
    #expect(!store.board.questions(askedBy: Fixture.web.id).isEmpty)
    scheduler.advance(by: .seconds(59))
    #expect(store.board.ticketQueue.isEmpty)
    scheduler.advance(by: .seconds(1))
    #expect(store.board.ticketQueue.map(\.id) == [Fixture.webQuestion.id])
    #expect(store.board.ticketQueue.first?.askedAt == Fixture.webQuestion.askedAt)
}

@MainActor
@Test func questionAnsweredWhileSnoozedNeverReturns() {
    let store = storeWithWaitingWebQuestion()
    let scheduler = ManualScheduler()
    SnoozeTicket(store: store, scheduler: scheduler).execute(Fixture.webQuestion.id)

    store.update { $0.resumeWork(of: Fixture.web.id) }
    scheduler.advance(by: .seconds(60))

    #expect(store.board.ticketQueue.isEmpty)
    #expect(store.board.questions(askedBy: Fixture.web.id).isEmpty)
}

@MainActor
@Test func snoozingAgainRestartsTheMinute() {
    let store = storeWithWaitingWebQuestion()
    let scheduler = ManualScheduler()
    let snoozeTicket = SnoozeTicket(store: store, scheduler: scheduler)
    snoozeTicket.execute(Fixture.webQuestion.id)
    scheduler.advance(by: .seconds(60))
    scheduler.advance(by: .seconds(30))

    snoozeTicket.execute(Fixture.webQuestion.id)
    scheduler.advance(by: .seconds(40))

    #expect(store.board.ticketQueue.isEmpty)
}

@MainActor
@Test func openTerminalShowsTheSessionsTerminal() {
    let store = storeWithWaitingWebQuestion()
    let navigator = SpyTerminalNavigator()

    OpenTerminal(store: store, navigator: navigator).execute(Fixture.web.id)

    #expect(navigator.shownSessions == [Fixture.web.id])
}

@MainActor
@Test func openTerminalIgnoresASessionThatEnded() {
    let navigator = SpyTerminalNavigator()

    OpenTerminal(store: SessionBoardStore(), navigator: navigator).execute(Fixture.web.id)

    #expect(navigator.shownSessions.isEmpty)
}

@Test func sessionFactoryNamesTheSessionAfterItsFolder() {
    let session = SessionFactory().makeSession(
        id: SessionID("abc"),
        workingDirectory: "/Users/me/Dev/dynamic-island/",
        host: HostEnvironment()
    )

    #expect(session.name == "dynamic-island")
    #expect(session.monogram == "D")
    #expect(SessionFactory.palette.contains(session.color))
}

@Test func sessionFactoryHandlesOddFolderNames() {
    #expect(SessionFactory.monogram(for: ".config") == "C")
    #expect(SessionFactory.monogram(for: "---") == "?")
    #expect(SessionFactory.folderName(of: "/") == "/")
    #expect(SessionFactory.folderName(of: "") == "session")
}

@Test func sessionKeepsTheSameColourEveryTime() {
    let factory = SessionFactory()
    let first = factory.makeSession(id: SessionID("abc"), workingDirectory: "/a", host: HostEnvironment())
    let second = factory.makeSession(id: SessionID("abc"), workingDirectory: "/b", host: HostEnvironment())

    #expect(first.color == second.color)
}

@MainActor
private struct InstallationScenario {
    let installer = StubHookInstaller()
    let consent = StubInstallationConsent()
    let preferences: StubInstallationPreferences

    init(hasDeclinedBefore: Bool = false) {
        preferences = StubInstallationPreferences(hasDeclinedInstallation: hasDeclinedBefore)
    }

    var manage: ManageHookInstallation {
        ManageHookInstallation(installer: installer, consent: consent, preferences: preferences)
    }
}

@MainActor
@Test func launchOfferInstallsOnlyWithConsent() {
    let scenario = InstallationScenario()

    #expect(scenario.manage.offerInstallationAtLaunch())

    #expect(scenario.consent.installQuestions == 1)
    #expect(scenario.installer.installCount == 1)
    #expect(scenario.manage.hooksAreInstalled)
}

@MainActor
@Test func decliningAtLaunchIsRememberedAndNeverAskedAgainAtLaunch() {
    let scenario = InstallationScenario()
    scenario.consent.agrees = false

    #expect(!scenario.manage.offerInstallationAtLaunch())
    #expect(scenario.preferences.hasDeclinedInstallation)

    scenario.consent.agrees = true
    #expect(!scenario.manage.offerInstallationAtLaunch())
    #expect(scenario.consent.installQuestions == 1)
    #expect(scenario.installer.installCount == 0)
}

@MainActor
@Test func installedHooksAreNotOfferedAtLaunch() {
    let scenario = InstallationScenario()
    scenario.installer.installed = true

    scenario.manage.offerInstallationAtLaunch()

    #expect(scenario.consent.installQuestions == 0)
    #expect(!scenario.preferences.hasDeclinedInstallation)
}

@MainActor
@Test func menuInstallStillAsksAndWorksAfterDecliningAtLaunch() {
    let scenario = InstallationScenario(hasDeclinedBefore: true)
    scenario.consent.agrees = false
    #expect(!scenario.manage.installOnRequest())
    #expect(scenario.installer.installCount == 0)

    scenario.consent.agrees = true
    #expect(scenario.manage.installOnRequest())

    #expect(scenario.consent.installQuestions == 2)
    #expect(scenario.installer.installCount == 1)
}

@MainActor
@Test func removalAsksFirst() {
    let scenario = InstallationScenario()
    scenario.installer.installed = true
    scenario.consent.agrees = false

    scenario.manage.removeInstallation()
    #expect(scenario.installer.uninstallCount == 0)

    scenario.consent.agrees = true
    scenario.manage.removeInstallation()
    #expect(scenario.installer.uninstallCount == 1)
    #expect(!scenario.manage.hooksAreInstalled)
}

@MainActor
@Test func installationFailureIsReportedToTheUser() {
    let scenario = InstallationScenario()
    scenario.installer.failure = InstallationFailure(message: "not valid JSON")

    #expect(!scenario.manage.offerInstallationAtLaunch())
    #expect(!scenario.manage.installOnRequest())
    #expect(!scenario.manage.hooksAreInstalled)
    #expect(scenario.consent.reportedFailures.count == 2)
    #expect(!scenario.preferences.hasDeclinedInstallation)
}
