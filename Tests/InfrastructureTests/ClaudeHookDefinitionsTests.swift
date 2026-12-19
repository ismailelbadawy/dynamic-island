import Foundation
import Infrastructure
import Testing

private let credentials = HookCredentials(
    token: String(repeating: "ab", count: 32),
    fileURL: URL(fileURLWithPath: "/Users/me/Library/Application Support/DynamicIsland/hook-authorization")
)
private let definitions = ClaudeHookDefinitions(endpoint: HookEndpoint(port: 52_815), credentials: credentials)

private func handler(for event: String) throws -> OrderedJSON {
    let group = try #require(definitions.groups.first { $0.event == event }?.group)
    return try #require(group["hooks"]?.arrayValue?.first)
}

@Test func sessionStartIsACommandHookBecauseHttpIsNotSupportedThere() throws {
    let sessionStart = try handler(for: "SessionStart")

    #expect(sessionStart["type"] == .string("command"))
    let command = try #require(sessionStart["command"]?.stringValue)
    #expect(command.contains("-H @'/Users/me/Library/Application Support/DynamicIsland/hook-authorization'"))
    #expect(command.contains("'http://127.0.0.1:52815/dynamic-island/hook'"))
    #expect(command.contains(#"-H "X-CF-Bundle-Identifier: ${__CFBundleIdentifier:-}""#))
    #expect(command.hasSuffix("|| true"))
    #expect(!command.contains(credentials.token))
}

@Test(arguments: ["SessionEnd", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "Notification", "Stop"])
func otherEventsAreHttpHooksWithTokenAndEnvironmentHeaders(event: String) throws {
    let http = try handler(for: event)

    #expect(http["type"] == .string("http"))
    #expect(http["url"] == .string("http://127.0.0.1:52815/dynamic-island/hook"))
    #expect(http["headers"]?["Authorization"] == .string("Bearer \(credentials.token)"))
    #expect(http["headers"]?["X-Term-Program"] == .string("${TERM_PROGRAM}"))
    #expect(
        http["allowedEnvVars"]
            == .array(
                ["TERM_PROGRAM", "CLAUDE_CODE_ENTRYPOINT", "VSCODE_PID", "TERM_SESSION_ID", "__CFBundleIdentifier"]
                    .map(OrderedJSON.string)
            )
    )
    let expectedTimeout = event == "PermissionRequest" ? "35" : "2"
    #expect(http["timeout"] == .number(expectedTimeout))
}

@Test func notificationOnlyListensToWaitingTypes() throws {
    let group = try #require(definitions.groups.first { $0.event == "Notification" }?.group)

    #expect(group["matcher"] == .string("permission_prompt|idle_prompt"))
}

@Test func islandHandlersAreRecognisedWhateverTheirPortButOthersAreNot() {
    let oldIsland = OrderedJSON.object([.init("url", .string("http://127.0.0.1:1234/dynamic-island/hook"))])
    let other = OrderedJSON.object([.init("url", .string("https://hooks.example.com/dynamic-island/hook"))])
    let command = OrderedJSON.object([.init("command", .string("say done"))])

    #expect(ClaudeHookDefinitions.isIslandHandler(oldIsland))
    #expect(!ClaudeHookDefinitions.isIslandHandler(other))
    #expect(!ClaudeHookDefinitions.isIslandHandler(command))
}

@Test func credentialsAreCreatedOnceAndReadableOnlyByTheUser() throws {
    let directory = try TemporaryDirectory()
    defer { directory.remove() }
    let supportDirectory = directory.url.appendingPathComponent("DynamicIsland")

    let created = try HookCredentials.loadOrCreate(in: supportDirectory)
    let loaded = try HookCredentials.loadOrCreate(in: supportDirectory)

    #expect(created == loaded)
    #expect(created.token.count == 64)
    let attributes = try FileManager.default.attributesOfItem(atPath: created.fileURL.path)
    #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    #expect(try String(contentsOf: created.fileURL, encoding: .utf8) == "Authorization: Bearer \(created.token)\n")
}
