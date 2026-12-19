/// Port: runs an action once a delay has passed, so time-based rules stay testable without real waiting.
@MainActor
public protocol DelayScheduler {
    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledAction
}

/// An action waiting in a `DelayScheduler`; cancelling it means it never runs.
@MainActor
public protocol ScheduledAction {
    func cancel()
}
