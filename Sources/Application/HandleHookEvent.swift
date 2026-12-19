import Domain

/// Use case: turn each Claude Code hook call into a change on the board, and answer it.
///
/// Every answer is immediate except a tool permission, which waits for the user's Allow or Deny on the island
/// for at most `permissionWaitDuration`. After that Claude Code shows its own prompt in the terminal.
@MainActor
public final class HandleHookEvent {
    public static let defaultPermissionWaitDuration: Duration = .seconds(30)

    private let store: SessionBoardStore
    private let pendingPermissions: PendingPermissions
    private let sessionFactory: SessionFactory
    private let now: @MainActor () -> ContinuousClock.Instant
    private let permissionWaitDuration: Duration
    private var lastQuestionNumber = 0

    public init(
        store: SessionBoardStore,
        pendingPermissions: PendingPermissions,
        sessionFactory: SessionFactory = SessionFactory(),
        permissionWaitDuration: Duration = defaultPermissionWaitDuration,
        now: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.store = store
        self.pendingPermissions = pendingPermissions
        self.sessionFactory = sessionFactory
        self.permissionWaitDuration = permissionWaitDuration
        self.now = now
    }

    public func handle(_ event: HookEvent) async -> HookReply {
        switch event.kind {
        case .sessionStarted:
            addSessionIfNew(from: event)
        case .sessionEnded:
            endSession(event.sessionID)
        case .permissionRequested(let request):
            return await askPermission(request, from: event)
        case .choiceQuestionAsked(let choice):
            addSessionIfNew(from: event)
            ask(choice.text, kind: .choice(options: choice.options), from: event.sessionID)
        case .stopped(let lastAssistantMessage):
            finishTurn(of: event, lastAssistantMessage: lastAssistantMessage)
        case .notified(let type, let message):
            notify(type, message: message, from: event)
        case .promptSubmitted, .toolUseStarting:
            addSessionIfNew(from: event)
            resumeWork(of: event.sessionID)
        case .unhandled:
            break
        }
        return .noDecision
    }

    /// True when Claude's last message, trimmed, ends with a question mark.
    nonisolated public static func endsWithQuestion(_ message: String?) -> Bool {
        guard let message else { return false }
        return message.reversed().first(where: { !$0.isWhitespace }) == "?"
    }

    private func addSessionIfNew(from event: HookEvent) {
        guard store.board.session(withID: event.sessionID) == nil else { return }
        let session = sessionFactory.makeSession(
            id: event.sessionID,
            workingDirectory: event.workingDirectory,
            host: event.host
        )
        store.update { $0.start(session) }
    }

    private func endSession(_ sessionID: SessionID) {
        withdrawPermissions(of: sessionID)
        store.update { $0.end(sessionID) }
    }

    private func askPermission(_ request: PermissionRequest, from event: HookEvent) async -> HookReply {
        addSessionIfNew(from: event)
        let text = "\(request.toolName): \(request.detail)"
        let questionID = ask(text, kind: .permission(request, isAnswerableOnIsland: true), from: event.sessionID)
        let decision = await pendingPermissions.waitForDecision(on: questionID, timeout: permissionWaitDuration)
        guard let decision else {
            // Claude Code now prompts in the terminal; the ticket stays so the user still sees the session waits.
            store.update { $0.moveToTerminal(questionID) }
            return .noDecision
        }
        return .permission(decision)
    }

    private func finishTurn(of event: HookEvent, lastAssistantMessage: String?) {
        addSessionIfNew(from: event)
        resumeWork(of: event.sessionID)
        if Self.endsWithQuestion(lastAssistantMessage), let message = lastAssistantMessage {
            ask(Self.trimmed(message), kind: .message, from: event.sessionID)
        } else {
            store.update { $0.markFinished(event.sessionID) }
        }
    }

    private func notify(_ type: NotificationType, message: String, from event: HookEvent) {
        guard type.meansWaitingForUser else { return }
        addSessionIfNew(from: event)
        // The notification usually repeats a question the island already shows.
        guard store.board.questions(askedBy: event.sessionID).isEmpty else { return }
        ask(message, kind: .message, from: event.sessionID)
    }

    private func resumeWork(of sessionID: SessionID) {
        withdrawPermissions(of: sessionID)
        store.update { $0.resumeWork(of: sessionID) }
    }

    /// Hands any permission the session still waits on back to Claude Code's own prompt.
    private func withdrawPermissions(of sessionID: SessionID) {
        for question in store.board.questions(askedBy: sessionID) {
            pendingPermissions.resolve(question.id, with: nil)
        }
    }

    @discardableResult
    private func ask(_ text: String, kind: QuestionKind, from sessionID: SessionID) -> QuestionID {
        lastQuestionNumber += 1
        let question = Question(
            id: QuestionID("\(sessionID.rawValue)#\(lastQuestionNumber)"),
            sessionID: sessionID,
            text: text,
            askedAt: now(),
            kind: kind
        )
        store.update { $0.ask(question) }
        return question.id
    }

    nonisolated private static func trimmed(_ text: String) -> String {
        let withoutLeading = text.drop(while: \.isWhitespace)
        return String(withoutLeading.reversed().drop(while: \.isWhitespace).reversed())
    }
}
