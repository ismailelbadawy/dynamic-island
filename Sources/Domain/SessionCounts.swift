/// How many sessions work, wait on the user, or finished their turn.
public struct SessionCounts: Equatable, Sendable {
    public let working: Int
    public let waiting: Int
    public let done: Int

    public init(working: Int, waiting: Int, done: Int) {
        self.working = working
        self.waiting = waiting
        self.done = done
    }
}

/// What a session is doing right now, as the island shows it.
public enum SessionActivity: Equatable, Sendable {
    case working
    case waiting
    case done
}

extension SessionBoard {
    /// Every session counts once: waiting (any question, snoozed ones too) beats done, done beats working.
    public var counts: SessionCounts {
        var working = 0
        var waiting = 0
        var done = 0
        for session in sessions {
            switch activity(of: session.id) {
            case .waiting: waiting += 1
            case .done: done += 1
            case .working: working += 1
            }
        }
        return SessionCounts(working: working, waiting: waiting, done: done)
    }

    /// What one session is doing: waiting (any question, snoozed ones too) beats done, done beats working.
    public func activity(of sessionID: SessionID) -> SessionActivity {
        if !questions(askedBy: sessionID).isEmpty { return .waiting }
        return isFinished(sessionID) ? .done : .working
    }

    /// The session the Claude row opens: one that waits first (its ticket may be snoozed), then the first
    /// that finished, else the newest session.
    public var sessionToOpen: Session? {
        sessions.first { !questions(askedBy: $0.id).isEmpty }
            ?? sessions.first { isFinished($0.id) }
            ?? sessions.last
    }
}
