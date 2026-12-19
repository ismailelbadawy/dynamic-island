/// Where the island listens for Claude Code hooks, and the headers that carry each hook's environment.
public struct HookEndpoint: Equatable, Sendable {
    /// A fixed port, written into the hooks at install time.
    public static let defaultPort: UInt16 = 52_815
    public static let path = "/dynamic-island/hook"
    public static let host = "127.0.0.1"

    /// The headers that carry the hook process's environment variables, and the variable each one carries.
    public static let environmentHeaders: [(header: String, variable: String)] = [
        ("X-Term-Program", "TERM_PROGRAM"),
        ("X-Claude-Code-Entrypoint", "CLAUDE_CODE_ENTRYPOINT"),
        ("X-VSCode-PID", "VSCODE_PID"),
        ("X-Term-Session-ID", "TERM_SESSION_ID"),
        ("X-CF-Bundle-Identifier", "__CFBundleIdentifier"),
    ]

    public let port: UInt16

    public init(port: UInt16 = defaultPort) {
        self.port = port
    }

    public var url: String {
        "http://\(Self.host):\(port)\(Self.path)"
    }
}
