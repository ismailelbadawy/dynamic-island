import Domain
import Foundation
import Infrastructure
import Testing

private let token = String(repeating: "7f", count: 32)

/// Collects what the server handed to its handler.
private actor RequestLog {
    private(set) var requests: [HTTPRequest] = []

    func record(_ request: HTTPRequest) {
        requests.append(request)
    }
}

private func startServer(
    reply: @escaping @Sendable (HTTPRequest) async -> Data? = { _ in nil }
) async throws -> (server: LocalHookServer, port: UInt16, log: RequestLog) {
    let log = RequestLog()
    let server = LocalHookServer(port: 0, token: token) { request in
        await log.record(request)
        return await reply(request)
    }
    let port = try await server.start()
    return (server, port, log)
}

private func post(
    to port: UInt16,
    path: String = HookEndpoint.path,
    authorization: String? = "Bearer \(token)",
    body: String = #"{"session_id":"a","cwd":"/w","hook_event_name":"Stop"}"#
) async throws -> (status: Int, body: Data) {
    let url = try #require(URL(string: "http://127.0.0.1:\(port)\(path)"))
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(authorization, forHTTPHeaderField: "Authorization")
    request.setValue("Apple_Terminal", forHTTPHeaderField: "X-Term-Program")
    request.httpBody = Data(body.utf8)
    let (data, response) = try await URLSession.shared.data(for: request)
    return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
}

@Test func authorisedHookReachesTheHandlerAndGetsItsAnswer() async throws {
    let (server, port, log) = try await startServer { _ in Data(#"{"ok":true}"#.utf8) }
    defer { server.stop() }

    let response = try await post(to: port)

    #expect(response.status == 200)
    #expect(String(decoding: response.body, as: UTF8.self) == #"{"ok":true}"#)
    let request = try #require(await log.requests.first)
    #expect(request.headers["x-term-program"] == "Apple_Terminal")
    #expect(String(decoding: request.body, as: UTF8.self).contains(#""hook_event_name":"Stop""#))
}

@Test func emptyAnswerIsAnEmptySuccess() async throws {
    let (server, port, _) = try await startServer()
    defer { server.stop() }

    let response = try await post(to: port)

    #expect(response.status == 200)
    #expect(response.body.isEmpty)
}

@Test(arguments: [nil, "Bearer wrong", "Bearer \(token)x"])
func requestsWithoutTheTokenAreRefused(authorization: String?) async throws {
    let (server, port, log) = try await startServer()
    defer { server.stop() }

    let response = try await post(to: port, authorization: authorization)

    #expect(response.status == 401)
    #expect(await log.requests.isEmpty)
}

@Test func otherPathsAreNotFound() async throws {
    let (server, port, log) = try await startServer()
    defer { server.stop() }

    let response = try await post(to: port, path: "/other")

    #expect(response.status == 404)
    #expect(await log.requests.isEmpty)
}

@Test func heldAnswerIsSentWhenTheHandlerReturns() async throws {
    let handler = HookRequestHandler.make { event in
        try? await Task.sleep(for: .milliseconds(300))
        return event.kind == .stopped(lastAssistantMessage: nil) ? .permission(.allow) : .noDecision
    }
    let (server, port, _) = try await startServer(reply: handler)
    defer { server.stop() }

    let started = ContinuousClock.now
    let response = try await post(to: port)

    #expect(ContinuousClock.now - started >= .milliseconds(300))
    #expect(String(decoding: response.body, as: UTF8.self).contains(#""behavior": "allow""#))
}

@Test func unreadablePayloadGetsAnEmptySuccessSoClaudeCodeShowsNoError() async throws {
    let handler = HookRequestHandler.make { _ in .permission(.deny) }
    let (server, port, _) = try await startServer(reply: handler)
    defer { server.stop() }

    let response = try await post(to: port, body: "not json")

    #expect(response.status == 200)
    #expect(response.body.isEmpty)
}

// MARK: - The installed SessionStart command

private func runSessionStartCommand(
    port: UInt16,
    credentials: HookCredentials,
    environment: [String: String]
) throws -> Int32 {
    let definitions = ClaudeHookDefinitions(endpoint: HookEndpoint(port: port), credentials: credentials)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", definitions.command]
    process.environment = environment.merging(["PATH": "/usr/bin:/bin"]) { first, _ in first }
    let input = Pipe()
    process.standardInput = input
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    input.fileHandleForWriting.write(
        Data(
            #"{"session_id":"s-1","cwd":"/Users/me/Dev/web","hook_event_name":"SessionStart","source":"startup"}"#.utf8
        )
    )
    try input.fileHandleForWriting.close()
    process.waitUntilExit()
    return process.terminationStatus
}

@Test func sessionStartCommandPostsItsInputWithTokenAndEnvironment() async throws {
    let directory = try TemporaryDirectory()
    defer { directory.remove() }
    let generated = try HookCredentials.loadOrCreate(in: directory.url.appendingPathComponent("Support's dir"))
    let log = RequestLog()
    let server = LocalHookServer(port: 0, token: generated.token) { request in
        await log.record(request)
        return nil
    }
    let port = try await server.start()
    defer { server.stop() }

    let status = try runSessionStartCommand(
        port: port,
        credentials: generated,
        environment: [
            "TERM_PROGRAM": "Apple_Terminal",
            "CLAUDE_CODE_ENTRYPOINT": "cli",
            "TERM_SESSION_ID": "w0t0p0:1234",
            "__CFBundleIdentifier": "com.apple.Terminal",
        ]
    )

    #expect(status == 0)
    let request = try #require(await log.requests.first)
    let event = try HookPayloadDecoder.decode(request.body, headers: request.headers)
    #expect(event.kind == .sessionStarted)
    #expect(event.sessionID == SessionID("s-1"))
    #expect(
        event.host
            == HostEnvironment(
                termProgram: "Apple_Terminal",
                claudeCodeEntrypoint: "cli",
                terminalSessionID: "w0t0p0:1234",
                bundleIdentifier: "com.apple.Terminal"
            )
    )
}

@Test func sessionStartCommandSucceedsQuietlyWhenTheIslandIsNotRunning() async throws {
    let directory = try TemporaryDirectory()
    defer { directory.remove() }
    let generated = try HookCredentials.loadOrCreate(in: directory.url)
    let server = LocalHookServer(port: 0, token: generated.token) { _ in nil }
    let closedPort = try await server.start()
    server.stop()
    try await Task.sleep(for: .milliseconds(100))

    #expect(try runSessionStartCommand(port: closedPort, credentials: generated, environment: [:]) == 0)
}
