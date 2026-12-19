import Domain

/// Holds hook calls that wait for the user to allow or deny a tool on the island.
///
/// Each wait ends with the user's decision, or with no decision once its time is up or the question is withdrawn.
@MainActor
public final class PendingPermissions {
    private let scheduler: any DelayScheduler
    private var waiters: [QuestionID: Waiter] = [:]

    private struct Waiter {
        let continuation: CheckedContinuation<PermissionDecision?, Never>
        let timeout: any ScheduledAction
    }

    public init(scheduler: any DelayScheduler) {
        self.scheduler = scheduler
    }

    public var waitingQuestionIDs: Set<QuestionID> {
        Set(waiters.keys)
    }

    /// Waits for `resolve`, or returns `nil` once `timeout` has passed.
    public func waitForDecision(on questionID: QuestionID, timeout: Duration) async -> PermissionDecision? {
        await withCheckedContinuation { continuation in
            resolve(questionID, with: nil)
            let timeoutAction = scheduler.schedule(after: timeout) { [weak self] in
                self?.resolve(questionID, with: nil)
            }
            waiters[questionID] = Waiter(continuation: continuation, timeout: timeoutAction)
        }
    }

    /// Ends the wait on a question; `nil` hands the decision back to Claude Code's own prompt.
    public func resolve(_ questionID: QuestionID, with decision: PermissionDecision?) {
        guard let waiter = waiters.removeValue(forKey: questionID) else { return }
        waiter.timeout.cancel()
        waiter.continuation.resume(returning: decision)
    }
}
