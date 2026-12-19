/// Identifies one question a session asked.
public struct QuestionID: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

/// Identifies one snooze of a question, so an old snooze ending cannot cut short a newer one.
public struct SnoozeToken: Hashable, Sendable {
    public let rawValue: Int

    public init(_ rawValue: Int) {
        self.rawValue = rawValue
    }
}

/// What kind of answer a question needs, which decides the buttons on its ticket.
public enum QuestionKind: Equatable, Sendable {
    /// A plain question, answered in the terminal.
    case message
    /// A tool waiting for permission. While `isAnswerableOnIsland` the island offers Allow and Deny;
    /// after that only the terminal can answer it.
    case permission(PermissionRequest, isAnswerableOnIsland: Bool)
    /// A multiple-choice question; the island shows the options read-only and the terminal takes the answer.
    case choice(options: [String])
}

/// A question a session asked and that blocks it until the user answers.
public struct Question: Equatable, Sendable, Identifiable {
    public let id: QuestionID
    public let sessionID: SessionID
    public let text: String
    public let askedAt: ContinuousClock.Instant
    public internal(set) var kind: QuestionKind
    /// Set while the user has snoozed the question's ticket off the island; the session still waits.
    public internal(set) var snooze: SnoozeToken?

    public init(
        id: QuestionID,
        sessionID: SessionID,
        text: String,
        askedAt: ContinuousClock.Instant,
        kind: QuestionKind = .message
    ) {
        self.id = id
        self.sessionID = sessionID
        self.text = text
        self.askedAt = askedAt
        self.kind = kind
        self.snooze = nil
    }

    public var isSnoozed: Bool { snooze != nil }

    /// True while the user can allow or deny the question right on the island.
    public var isAnswerableOnIsland: Bool {
        if case .permission(_, isAnswerableOnIsland: true) = kind { return true }
        return false
    }

    public func waitingDuration(at now: ContinuousClock.Instant) -> Duration {
        max(.zero, now - askedAt)
    }
}
