import Domain
import Foundation

/// Reads a Claude Code hook's JSON input and environment headers into a `HookEvent`.
public enum HookPayloadDecoder {
    public struct DecodingFailure: Error, Equatable {
        public let reason: String
    }

    private struct Payload: Decodable {
        let sessionID: String
        let cwd: String?
        let hookEventName: String
        let toolName: String?
        let toolInput: JSONValue?
        let lastAssistantMessage: String?
        let message: String?
        let notificationType: String?

        enum CodingKeys: String, CodingKey {
            case sessionID = "session_id"
            case cwd
            case hookEventName = "hook_event_name"
            case toolName = "tool_name"
            case toolInput = "tool_input"
            case lastAssistantMessage = "last_assistant_message"
            case message
            case notificationType = "notification_type"
        }
    }

    /// `headers` keys are matched without regard to case, as HTTP header names are.
    public static func decode(_ body: Data, headers: [String: String]) throws -> HookEvent {
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: body)
        } catch {
            throw DecodingFailure(reason: "not a Claude Code hook payload: \(error)")
        }
        return HookEvent(
            sessionID: SessionID(payload.sessionID),
            workingDirectory: payload.cwd ?? "",
            host: hostEnvironment(from: headers),
            kind: kind(of: payload)
        )
    }

    static func hostEnvironment(from headers: [String: String]) -> HostEnvironment {
        let lowercased = Dictionary(
            headers.map { ($0.key.lowercased(), $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        func value(_ header: String) -> String? {
            lowercased[header.lowercased()]?.trimmingCharacters(in: .whitespaces)
        }
        return HostEnvironment(
            termProgram: value("X-Term-Program"),
            claudeCodeEntrypoint: value("X-Claude-Code-Entrypoint"),
            visualStudioCodeProcessID: value("X-VSCode-PID"),
            terminalSessionID: value("X-Term-Session-ID"),
            bundleIdentifier: value("X-CF-Bundle-Identifier")
        )
    }

    private static func kind(of payload: Payload) -> HookEvent.Kind {
        switch payload.hookEventName {
        case "SessionStart":
            return .sessionStarted
        case "SessionEnd":
            return .sessionEnded
        case "PermissionRequest":
            return permissionKind(toolName: payload.toolName ?? "Tool", toolInput: payload.toolInput)
        case "Stop":
            return .stopped(lastAssistantMessage: payload.lastAssistantMessage)
        case "Notification":
            return .notified(
                NotificationType(rawValue: payload.notificationType ?? ""),
                message: payload.message ?? "Claude is waiting for you"
            )
        case "UserPromptSubmit":
            return .promptSubmitted
        case "PreToolUse":
            return .toolUseStarting
        default:
            return .unhandled(payload.hookEventName)
        }
    }

    private static func permissionKind(toolName: String, toolInput: JSONValue?) -> HookEvent.Kind {
        if toolName == "AskUserQuestion", let choice = choiceQuestion(from: toolInput) {
            return .choiceQuestionAsked(choice)
        }
        return .permissionRequested(PermissionRequest(toolName: toolName, detail: detail(of: toolInput)))
    }

    /// The first question of an `AskUserQuestion` call, with its option labels.
    private static func choiceQuestion(from toolInput: JSONValue?) -> ChoiceQuestion? {
        guard case .array(let questions) = toolInput?["questions"], let first = questions.first,
            case .string(let text) = first["question"]
        else { return nil }
        var options: [String] = []
        if case .array(let optionValues) = first["options"] {
            options = optionValues.compactMap { option in
                if case .string(let label) = option["label"] { return label }
                return nil
            }
        }
        let moreQuestions = questions.count - 1
        let fullText = moreQuestions > 0 ? "\(text) (+\(moreQuestions) more)" : text
        return ChoiceQuestion(text: fullText, options: options)
    }

    /// The most telling field of a tool's input: the command, file, URL or pattern it acts on.
    private static func detail(of toolInput: JSONValue?) -> String {
        for key in ["command", "file_path", "notebook_path", "url", "pattern", "query", "description", "prompt"] {
            if case .string(let value) = toolInput?[key], !value.isEmpty {
                return value
            }
        }
        return ""
    }
}

/// A loosely typed JSON value, for tool inputs whose shape depends on the tool.
indirect enum JSONValue: Decodable, Equatable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    subscript(key: String) -> JSONValue? {
        guard case .object(let members) = self else { return nil }
        return members[key]
    }
}
