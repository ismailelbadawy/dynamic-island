/// The environment variables of the process that ran a Claude Code hook, which tell where the session lives.
public struct HostEnvironment: Equatable, Sendable {
    public let termProgram: String?
    public let claudeCodeEntrypoint: String?
    public let visualStudioCodeProcessID: String?
    public let terminalSessionID: String?
    public let bundleIdentifier: String?

    public init(
        termProgram: String? = nil,
        claudeCodeEntrypoint: String? = nil,
        visualStudioCodeProcessID: String? = nil,
        terminalSessionID: String? = nil,
        bundleIdentifier: String? = nil
    ) {
        self.termProgram = Self.nonEmpty(termProgram)
        self.claudeCodeEntrypoint = Self.nonEmpty(claudeCodeEntrypoint)
        self.visualStudioCodeProcessID = Self.nonEmpty(visualStudioCodeProcessID)
        self.terminalSessionID = Self.nonEmpty(terminalSessionID)
        self.bundleIdentifier = Self.nonEmpty(bundleIdentifier)
    }

    /// The app the user answers the session in.
    public var application: HostApplication {
        if claudeCodeEntrypoint == "claude-vscode" || visualStudioCodeProcessID != nil {
            return .visualStudioCodeExtension
        }
        if termProgram == "vscode" || bundleIdentifier == HostApplication.visualStudioCodeBundleIdentifier {
            return .visualStudioCodeTerminal
        }
        if termProgram == "Apple_Terminal" {
            return .terminal
        }
        return .other(bundleIdentifier: bundleIdentifier)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}

/// Where a session runs, as far as the island needs to know to bring it to the front.
public enum HostApplication: Equatable, Sendable {
    public static let visualStudioCodeBundleIdentifier = "com.microsoft.VSCode"
    public static let terminalBundleIdentifier = "com.apple.Terminal"

    /// The Claude Code extension inside Visual Studio Code.
    case visualStudioCodeExtension
    /// The Claude Code CLI in Visual Studio Code's integrated terminal.
    case visualStudioCodeTerminal
    /// The Claude Code CLI in Terminal.app.
    case terminal
    /// Anything else; the bundle identifier of the app that launched the CLI, when known.
    case other(bundleIdentifier: String?)

    public var displayName: String {
        switch self {
        case .visualStudioCodeExtension, .visualStudioCodeTerminal: "VS Code"
        case .terminal: "Terminal"
        case .other: "terminal"
        }
    }
}

/// The label a session wears on the island: the Claude Code extension in VS Code, the CLI in VS Code's
/// integrated terminal, or the CLI in a terminal app.
public enum SessionSource: Equatable, Sendable {
    case visualStudioCodeExtension
    case visualStudioCodeTerminal
    case terminal

    public var displayName: String {
        switch self {
        case .visualStudioCodeExtension: "Claude Code in VS Code"
        case .visualStudioCodeTerminal: "VS Code terminal"
        case .terminal: "Terminal"
        }
    }
}

extension HostApplication {
    /// Any terminal app other than VS Code (Terminal, iTerm, Ghostty…) wears the terminal label.
    public var source: SessionSource {
        switch self {
        case .visualStudioCodeExtension: .visualStudioCodeExtension
        case .visualStudioCodeTerminal: .visualStudioCodeTerminal
        case .terminal, .other: .terminal
        }
    }
}

extension Session {
    public var source: SessionSource { host.application.source }
}
