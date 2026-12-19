import Domain

/// Use case: announce every newly asked question for a short while, so the island can notify on its own.
@MainActor
public final class AnnounceNewQuestions {
    public static let defaultDisplayDuration: Duration = .seconds(4)

    /// The question being announced right now, if any.
    public private(set) var announcement: Question?

    private let scheduler: any DelayScheduler
    private let displayDuration: Duration
    private var knownQuestionIDs: Set<QuestionID> = []
    private var scheduledEnd: (any ScheduledAction)?
    private var subscribers: [(Question?) -> Void] = []

    public init(
        store: SessionBoardStore,
        scheduler: any DelayScheduler,
        displayDuration: Duration = defaultDisplayDuration
    ) {
        self.scheduler = scheduler
        self.displayDuration = displayDuration
        store.subscribe { [weak self] board in
            self?.boardChanged(board)
        }
    }

    /// Calls `subscriber` now with the current announcement and again whenever it changes.
    public func subscribe(_ subscriber: @escaping (Question?) -> Void) {
        subscribers.append(subscriber)
        subscriber(announcement)
    }

    private func boardChanged(_ board: SessionBoard) {
        let newQuestions = board.questions.filter { !knownQuestionIDs.contains($0.id) }
        // Questions leave the board once answered, so only the ones still on it need remembering.
        knownQuestionIDs = Set(board.questions.map(\.id))

        if let newest = newQuestions.last {
            announce(newest)
        } else if let current = announcement, !Self.stillWaits(current, on: board) {
            endAnnouncement()
        }
    }

    private func announce(_ question: Question) {
        scheduledEnd?.cancel()
        setAnnouncement(question)
        scheduledEnd = scheduler.schedule(after: displayDuration) { [weak self] in
            self?.endAnnouncement()
        }
    }

    private func endAnnouncement() {
        scheduledEnd?.cancel()
        scheduledEnd = nil
        setAnnouncement(nil)
    }

    private func setAnnouncement(_ question: Question?) {
        guard question != announcement else { return }
        announcement = question
        for subscriber in subscribers {
            subscriber(question)
        }
    }

    private static func stillWaits(_ question: Question, on board: SessionBoard) -> Bool {
        board.question(withID: question.id) != nil
    }
}
