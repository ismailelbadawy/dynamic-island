import Foundation

/// The hook entries the island adds to Claude Code's settings.
///
/// SessionStart only supports command hooks, so it posts its input with `curl`; every other event uses an
/// `http` hook. All of them go to the same local endpoint and carry the same environment headers.
public struct ClaudeHookDefinitions: Sendable {
    /// Seconds Claude Code waits for a hook that answers at once.
    public static let quickTimeoutSeconds = 2
    /// Seconds Claude Code waits for a permission hook: the island holds it for 30 s, plus some slack.
    public static let permissionTimeoutSeconds = 35
    /// Seconds Claude Code waits for the SessionStart command; `curl` itself gives up after 2 s.
    public static let commandTimeoutSeconds = 5

    public let endpoint: HookEndpoint
    public let credentials: HookCredentials

    public init(endpoint: HookEndpoint, credentials: HookCredentials) {
        self.endpoint = endpoint
        self.credentials = credentials
    }

    /// Each event with the matcher group the island adds to it, in the order they are written.
    public var groups: [(event: String, group: OrderedJSON)] {
        [
            ("SessionStart", group(handler: commandHandler)),
            ("SessionEnd", group(handler: httpHandler(timeout: Self.quickTimeoutSeconds))),
            ("UserPromptSubmit", group(handler: httpHandler(timeout: Self.quickTimeoutSeconds))),
            ("PreToolUse", group(handler: httpHandler(timeout: Self.quickTimeoutSeconds))),
            ("PermissionRequest", group(handler: httpHandler(timeout: Self.permissionTimeoutSeconds))),
            (
                "Notification",
                group(matcher: "permission_prompt|idle_prompt", handler: httpHandler(timeout: Self.quickTimeoutSeconds))
            ),
            ("Stop", group(handler: httpHandler(timeout: Self.quickTimeoutSeconds))),
        ]
    }

    /// True for any handler that posts to the island, whatever port or token it was installed with.
    public static func isIslandHandler(_ handler: OrderedJSON) -> Bool {
        if let url = handler["url"]?.stringValue {
            return url.hasPrefix("http://\(HookEndpoint.host):") && url.hasSuffix(HookEndpoint.path)
        }
        if let command = handler["command"]?.stringValue {
            return command.contains("\(HookEndpoint.host):") && command.contains(HookEndpoint.path)
        }
        return false
    }

    /// The SessionStart command: posts stdin to the island, never prints, and always succeeds.
    public var command: String {
        var parts = [
            "/usr/bin/curl -s -m 2 -o /dev/null",
            "-H 'Content-Type: application/json'",
            "-H @\(Self.shellQuoted(credentials.fileURL.path))",
        ]
        for (header, variable) in HookEndpoint.environmentHeaders {
            parts.append("-H \"\(header): ${\(variable):-}\"")
        }
        parts.append("--data-binary @- \(Self.shellQuoted(endpoint.url)) >/dev/null 2>&1 || true")
        return parts.joined(separator: " ")
    }

    private var commandHandler: OrderedJSON {
        .object([
            .init("type", .string("command")),
            .init("command", .string(command)),
            .init("timeout", .number("\(Self.commandTimeoutSeconds)")),
        ])
    }

    private func httpHandler(timeout: Int) -> OrderedJSON {
        var headers: [OrderedJSON.Member] = [.init("Authorization", .string(credentials.authorizationHeaderValue))]
        for (header, variable) in HookEndpoint.environmentHeaders {
            headers.append(.init(header, .string("${\(variable)}")))
        }
        return .object([
            .init("type", .string("http")),
            .init("url", .string(endpoint.url)),
            .init("headers", .object(headers)),
            .init("allowedEnvVars", .array(HookEndpoint.environmentHeaders.map { .string($0.variable) })),
            .init("timeout", .number("\(timeout)")),
        ])
    }

    private func group(matcher: String? = nil, handler: OrderedJSON) -> OrderedJSON {
        var members: [OrderedJSON.Member] = []
        if let matcher {
            members.append(.init("matcher", .string(matcher)))
        }
        members.append(.init("hooks", .array([handler])))
        return .object(members)
    }

    /// Wraps text in single quotes for `sh`, so paths with spaces or quotes stay one argument.
    static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
