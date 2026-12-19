import Domain

/// Use case: take a question's ticket off the island for a while; it then returns to its original place in the queue.
///
/// The session keeps waiting in its terminal the whole time, and answering there removes the question for good.
@MainActor
public final class SnoozeTicket {
    public static let defaultSnoozeDuration: Duration = .seconds(60)

    private let store: SessionBoardStore
    private let scheduler: any DelayScheduler
    private let snoozeDuration: Duration
    private var lastTokenNumber = 0

    public init(
        store: SessionBoardStore,
        scheduler: any DelayScheduler,
        snoozeDuration: Duration = defaultSnoozeDuration
    ) {
        self.store = store
        self.scheduler = scheduler
        self.snoozeDuration = snoozeDuration
    }

    public func execute(_ questionID: QuestionID) {
        lastTokenNumber += 1
        let token = SnoozeToken(lastTokenNumber)
        store.update { $0.snooze(questionID, token: token) }
        _ = scheduler.schedule(after: snoozeDuration) { [store] in
            store.update { $0.endSnooze(questionID, token: token) }
        }
    }
}
