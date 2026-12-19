import Domain

@MainActor
final class SpyTerminalNavigator: TerminalNavigator {
    private(set) var shownSessions: [SessionID] = []

    func showTerminal(for session: Session) {
        shownSessions.append(session.id)
    }
}

enum Fixture {
    static let start = ContinuousClock.now
    static let web = Session(
        id: SessionID("web"),
        name: "web",
        monogram: "W",
        color: ChipColor(hex: 0x8F86E8),
        workingDirectory: "/Users/me/Dev/web",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
    static let api = Session(
        id: SessionID("api"),
        name: "api",
        monogram: "A",
        color: ChipColor(hex: 0xF6C7A8),
        workingDirectory: "/Users/me/Dev/api",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
    static let apiQuestion = Question(
        id: QuestionID("api-1"),
        sessionID: api.id,
        text: "Should I add a database migration for the new users table, or alter the existing one?",
        askedAt: start + .seconds(15)
    )
    static let webQuestion = Question(
        id: QuestionID("web-1"),
        sessionID: web.id,
        text: "Which auth provider should I use: OAuth or magic link?",
        askedAt: start
    )
}

/// A scheduler whose time only moves when a test advances it.
@MainActor
final class ManualScheduler: DelayScheduler {
    private final class Entry: ScheduledAction {
        let dueAt: Duration
        let action: @MainActor () -> Void
        var isCancelled = false

        init(dueAt: Duration, action: @escaping @MainActor () -> Void) {
            self.dueAt = dueAt
            self.action = action
        }

        func cancel() {
            isCancelled = true
        }
    }

    private(set) var now: Duration = .zero
    private var entries: [Entry] = []

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledAction {
        let entry = Entry(dueAt: now + delay, action: action)
        entries.append(entry)
        return entry
    }

    func advance(by duration: Duration) {
        now += duration
        let due = entries.filter { !$0.isCancelled && $0.dueAt <= now }
        entries.removeAll { $0.isCancelled || $0.dueAt <= now }
        for entry in due {
            entry.action()
        }
    }
}

/// Used from one test at a time.
final class StubHookInstaller: HookInstaller, @unchecked Sendable {
    var installed = false
    var failure: InstallationFailure?
    private(set) var installCount = 0
    private(set) var uninstallCount = 0

    func isInstalled() throws -> Bool {
        if let failure { throw failure }
        return installed
    }

    func install() throws {
        if let failure { throw failure }
        installCount += 1
        installed = true
    }

    func uninstall() throws {
        if let failure { throw failure }
        uninstallCount += 1
        installed = false
    }
}

@MainActor
final class StubInstallationConsent: InstallationConsent {
    var agrees = true
    private(set) var installQuestions = 0
    private(set) var removeQuestions = 0
    private(set) var reportedFailures: [InstallationFailure] = []

    func userAgreesToInstallHooks() -> Bool {
        installQuestions += 1
        return agrees
    }

    func userAgreesToRemoveHooks() -> Bool {
        removeQuestions += 1
        return agrees
    }

    func report(_ failure: InstallationFailure) {
        reportedFailures.append(failure)
    }
}

@MainActor
final class StubInstallationPreferences: InstallationPreferences {
    private(set) var hasDeclinedInstallation = false

    init(hasDeclinedInstallation: Bool = false) {
        self.hasDeclinedInstallation = hasDeclinedInstallation
    }

    func recordDeclinedInstallation() {
        hasDeclinedInstallation = true
    }
}

@MainActor
final class SpyMediaPlayerController: MediaPlayerController {
    private(set) var sent: [(MediaCommand, MediaPlayer)] = []

    func send(_ command: MediaCommand, to player: MediaPlayer) {
        sent.append((command, player))
    }
}

@MainActor
final class StubSleepPreventer: SleepPreventer {
    var grants = true
    private(set) var isPreventingSleep = false

    func preventSleep() -> Bool {
        isPreventingSleep = grants
        return grants
    }

    func allowSleep() {
        isPreventingSleep = false
    }
}

@MainActor
final class StubPowerAssertionMonitor: PowerAssertionMonitor {
    var records: [PowerAssertionRecord] = []

    func assertionsHeldByOtherProcesses() -> [PowerAssertionRecord] {
        records
    }
}
