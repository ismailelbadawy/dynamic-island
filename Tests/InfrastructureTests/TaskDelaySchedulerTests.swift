import Infrastructure
import Testing

@MainActor
@Test func scheduledActionRunsAfterTheDelay() async throws {
    var didRun = false
    _ = TaskDelayScheduler().schedule(after: .milliseconds(10)) { didRun = true }

    try await Task.sleep(for: .milliseconds(200))

    #expect(didRun)
}

@MainActor
@Test func cancelledActionNeverRuns() async throws {
    var didRun = false
    let scheduled = TaskDelayScheduler().schedule(after: .milliseconds(10)) { didRun = true }

    scheduled.cancel()
    try await Task.sleep(for: .milliseconds(200))

    #expect(!didRun)
}
