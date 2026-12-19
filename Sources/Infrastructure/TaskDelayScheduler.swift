import Domain

/// Adapter: schedules actions on the main actor with Swift concurrency sleeps.
@MainActor
public struct TaskDelayScheduler: DelayScheduler {
    private struct TaskAction: ScheduledAction {
        let task: Task<Void, Never>

        func cancel() {
            task.cancel()
        }
    }

    public init() {}

    public func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledAction {
        let task = Task { @MainActor in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            action()
        }
        return TaskAction(task: task)
    }
}
