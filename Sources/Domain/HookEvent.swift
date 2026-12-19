/// One Claude Code hook call, reduced to what the island acts on.
public struct HookEvent: Equatable, Sendable {
    public let sessionID: SessionID
    public let workingDirectory: String
    public let host: HostEnvironment
    public let kind: Kind

    public enum Kind: Equatable, Sendable {
        case sessionStarted
        case sessionEnded
        /// Claude asks for permission to use a tool, which the user may answer on the island.
        case permissionRequested(PermissionRequest)
        /// Claude asks the user a multiple-choice question (the `AskUserQuestion` tool); it is answered in the terminal.
        case choiceQuestionAsked(ChoiceQuestion)
        case stopped(lastAssistantMessage: String?)
        case notified(NotificationType, message: String)
        case promptSubmitted
        case toolUseStarting
        /// Any other hook event; the island ignores it.
        case unhandled(String)
    }

    public init(sessionID: SessionID, workingDirectory: String, host: HostEnvironment, kind: Kind) {
        self.sessionID = sessionID
        self.workingDirectory = workingDirectory
        self.host = host
        self.kind = kind
    }
}

/// A tool call waiting for the user's permission.
public struct PermissionRequest: Equatable, Sendable {
    public let toolName: String
    /// What the tool is about to do, such as the Bash command or the file path.
    public let detail: String

    public init(toolName: String, detail: String) {
        self.toolName = toolName
        self.detail = detail
    }
}

/// A question with fixed options that Claude asks through the `AskUserQuestion` tool.
public struct ChoiceQuestion: Equatable, Sendable {
    public let text: String
    public let options: [String]

    public init(text: String, options: [String]) {
        self.text = text
        self.options = options
    }
}

/// The Claude Code notification types the island reacts to.
public enum NotificationType: Equatable, Sendable {
    case permissionPrompt
    case idlePrompt
    case other(String)

    public init(rawValue: String) {
        switch rawValue {
        case "permission_prompt": self = .permissionPrompt
        case "idle_prompt": self = .idlePrompt
        default: self = .other(rawValue)
        }
    }

    /// True for the notifications that mean the session waits for the user.
    ///
    /// `idle_prompt` is left out: it only repeats, a minute later, that a session finished, and finished sessions
    /// stay quiet.
    public var meansWaitingForUser: Bool {
        self == .permissionPrompt
    }
}

/// The user's answer to a permission request.
public enum PermissionDecision: Equatable, Sendable {
    case allow
    case deny
}

/// What the island answers to a hook call.
public enum HookReply: Equatable, Sendable {
    /// An empty answer, so Claude Code carries on as if the island were not there.
    case noDecision
    case permission(PermissionDecision)
}
