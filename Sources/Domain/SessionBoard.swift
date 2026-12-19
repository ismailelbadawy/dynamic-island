/// The state of all sessions and their waiting questions, and the "take a number" queue rules.
public struct SessionBoard: Equatable, Sendable {
    /// Sessions in the order they started; this order never changes.
    public private(set) var sessions: [Session] = []
    /// Every question still waiting for the user, in the order it was asked.
    public private(set) var questions: [Question] = []
    /// Sessions that finished their turn without asking anything.
    public private(set) var finishedSessionIDs: Set<SessionID> = []

    public init() {}

    /// Adds a session at the end; a session that is already on the board keeps its place.
    public mutating func start(_ session: Session) {
        guard self.session(withID: session.id) == nil else { return }
        sessions.append(session)
    }

    /// Removes a session together with its questions.
    public mutating func end(_ sessionID: SessionID) {
        sessions.removeAll { $0.id == sessionID }
        questions.removeAll { $0.sessionID == sessionID }
        finishedSessionIDs.remove(sessionID)
    }

    /// Adds a question from a session on the board; a waiting question replaces the session's "finished" mark.
    public mutating func ask(_ question: Question) {
        guard session(withID: question.sessionID) != nil,
            !questions.contains(where: { $0.id == question.id })
        else { return }
        questions.append(question)
        finishedSessionIDs.remove(question.sessionID)
    }

    /// Removes a question because it was answered.
    public mutating func resolve(_ questionID: QuestionID) {
        questions.removeAll { $0.id == questionID }
    }

    /// The session works again: it no longer waits for anything and is no longer finished.
    public mutating func resumeWork(of sessionID: SessionID) {
        questions.removeAll { $0.sessionID == sessionID }
        finishedSessionIDs.remove(sessionID)
    }

    /// Marks a session that finished its turn and waits for nothing.
    public mutating func markFinished(_ sessionID: SessionID) {
        guard session(withID: sessionID) != nil else { return }
        finishedSessionIDs.insert(sessionID)
    }

    /// The permission can now only be answered in the terminal; the ticket keeps its place in the queue.
    public mutating func moveToTerminal(_ questionID: QuestionID) {
        updateQuestion(questionID) { question in
            guard case .permission(let request, isAnswerableOnIsland: true) = question.kind else { return }
            question.kind = .permission(request, isAnswerableOnIsland: false)
        }
    }

    /// Takes a question's ticket off the island until `endSnooze` is called with the same token.
    public mutating func snooze(_ questionID: QuestionID, token: SnoozeToken) {
        updateQuestion(questionID) { $0.snooze = token }
    }

    /// Puts the ticket back in the queue at its original place, as it keeps its original `askedAt`.
    public mutating func endSnooze(_ questionID: QuestionID, token: SnoozeToken) {
        updateQuestion(questionID) { question in
            guard question.snooze == token else { return }
            question.snooze = nil
        }
    }

    /// Waiting questions the island shows, longest-waiting first.
    public var ticketQueue: [Question] {
        questions
            .enumerated()
            .filter { !$0.element.isSnoozed }
            .sorted { ($0.element.askedAt, $0.offset) < ($1.element.askedAt, $1.offset) }
            .map(\.element)
    }

    public func session(withID sessionID: SessionID) -> Session? {
        sessions.first { $0.id == sessionID }
    }

    public func question(withID questionID: QuestionID) -> Question? {
        questions.first { $0.id == questionID }
    }

    /// Every question the session waits on, whether or not its ticket is on the island right now.
    public func questions(askedBy sessionID: SessionID) -> [Question] {
        questions.filter { $0.sessionID == sessionID }
    }

    public func hasTicket(for sessionID: SessionID) -> Bool {
        ticketQueue.contains { $0.sessionID == sessionID }
    }

    public func isFinished(_ sessionID: SessionID) -> Bool {
        finishedSessionIDs.contains(sessionID)
    }

    private mutating func updateQuestion(_ questionID: QuestionID, change: (inout Question) -> Void) {
        guard let index = questions.firstIndex(where: { $0.id == questionID }) else { return }
        change(&questions[index])
    }
}
