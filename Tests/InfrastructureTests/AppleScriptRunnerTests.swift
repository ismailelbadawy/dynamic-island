import Domain
import Foundation
import Synchronization
import Testing

@testable import Infrastructure

/// Counts permission checks; each one blocks until `release()` (or for good, if never released).
private final class PermissionCheckStub: Sendable {
    private let calls = Mutex(0)
    private let gate = DispatchSemaphore(value: 0)
    private let answer: Bool
    private let blocks: Bool

    init(answer: Bool, blocks: Bool) {
        self.answer = answer
        self.blocks = blocks
    }

    var callCount: Int { calls.withLock { $0 } }

    func check(_ player: MediaPlayer) -> Bool {
        calls.withLock { $0 += 1 }
        if blocks { gate.wait() }
        return answer
    }

    func release() { gate.signal() }
}

@MainActor
private func isAllowed(_ runner: AppleScriptRunner, for player: MediaPlayer = .spotify) async -> Bool {
    await withCheckedContinuation { continuation in
        runner.isAutomationAllowed(for: player) { continuation.resume(returning: $0) }
    }
}

@MainActor
@Test func aPermissionCheckThatNeverAnswersCountsAsNotAllowed() async {
    let stub = PermissionCheckStub(answer: true, blocks: true)
    let runner = AppleScriptRunner(checkPermission: stub.check)
    defer { stub.release() }

    let started = Date()
    #expect(await isAllowed(runner) == false)
    #expect(Date().timeIntervalSince(started) < 3)
}

@MainActor
@Test func aHangingPermissionCheckDoesNotStallScripts() async {
    let stub = PermissionCheckStub(answer: true, blocks: true)
    let runner = AppleScriptRunner(checkPermission: stub.check)
    defer { stub.release() }

    runner.isAutomationAllowed(for: .spotify) { _ in }
    let result = await withCheckedContinuation { continuation in
        runner.run("return 42") { continuation.resume(returning: $0?.int32Value) }
    }

    #expect(result == 42)
}

@MainActor
@Test func onlyOnePermissionCheckPerPlayerRunsAtATime() async {
    let stub = PermissionCheckStub(answer: true, blocks: true)
    let runner = AppleScriptRunner(checkPermission: stub.check)
    defer { stub.release() }

    _ = await isAllowed(runner)
    #expect(await isAllowed(runner) == false)
    #expect(stub.callCount == 1)
}

@MainActor
@Test func aGrantedPermissionIsRemembered() async {
    let stub = PermissionCheckStub(answer: true, blocks: false)
    let runner = AppleScriptRunner(checkPermission: stub.check)

    #expect(await isAllowed(runner))
    #expect(await isAllowed(runner))
    #expect(stub.callCount == 1)
}

@MainActor
@Test func aRefusedPermissionIsAskedAgainLater() async {
    let stub = PermissionCheckStub(answer: false, blocks: false)
    let runner = AppleScriptRunner(checkPermission: stub.check)

    #expect(await isAllowed(runner) == false)
    try? await Task.sleep(for: .milliseconds(50))
    #expect(await isAllowed(runner) == false)
    #expect(stub.callCount == 2)
}
