import Domain
import Foundation
import Infrastructure
import Testing

private func decode(_ json: String, headers: [String: String] = [:]) throws -> HookEvent {
    try HookPayloadDecoder.decode(Data(json.utf8), headers: headers)
}

@Test func askUserQuestionPermissionBecomesAReadOnlyChoice() throws {
    let event = try decode(
        #"""
        {
          "session_id": "6a1f",
          "transcript_path": "/Users/me/.claude/projects/x/6a1f.jsonl",
          "cwd": "/Users/me/Dev/greeter",
          "permission_mode": "default",
          "hook_event_name": "PermissionRequest",
          "tool_name": "AskUserQuestion",
          "tool_input": {
            "questions": [
              {
                "question": "Should greet() say \"Hi\" or \"Hello\"?",
                "header": "Greeting",
                "options": [
                  {"label": "Hi", "description": "Short and casual"},
                  {"label": "Hello", "description": "A little more formal"}
                ],
                "multiSelect": false
              }
            ]
          }
        }
        """#
    )

    #expect(event.sessionID == SessionID("6a1f"))
    #expect(event.workingDirectory == "/Users/me/Dev/greeter")
    #expect(
        event.kind
            == .choiceQuestionAsked(
                ChoiceQuestion(text: "Should greet() say \"Hi\" or \"Hello\"?", options: ["Hi", "Hello"])
            )
    )
}

@Test func bashPermissionRequestCarriesTheCommand() throws {
    let event = try decode(
        #"""
        {"session_id":"abc123","transcript_path":"/t.jsonl","cwd":"/Users/me/web","permission_mode":"default",
         "hook_event_name":"PermissionRequest","tool_name":"Bash",
         "tool_input":{"command":"rm -rf node_modules","description":"Remove node_modules directory"},
         "permission_suggestions":[{"type":"addRules","rules":[{"toolName":"Bash","ruleContent":"rm -rf node_modules"}],
         "behavior":"allow","destination":"localSettings"}]}
        """#
    )

    #expect(event.kind == .permissionRequested(PermissionRequest(toolName: "Bash", detail: "rm -rf node_modules")))
}

@Test func editPermissionRequestCarriesTheFilePath() throws {
    let event = try decode(
        #"{"session_id":"a","cwd":"/w","hook_event_name":"PermissionRequest","tool_name":"Edit","tool_input":{"file_path":"/w/main.swift","old_string":"a","new_string":"b"}}"#
    )

    #expect(event.kind == .permissionRequested(PermissionRequest(toolName: "Edit", detail: "/w/main.swift")))
}

@Test func stopCarriesTheLastAssistantMessage() throws {
    let event = try decode(
        #"{"session_id":"a","cwd":"/w","hook_event_name":"Stop","stop_hook_active":false,"last_assistant_message":"Hi or Hello?"}"#
    )

    #expect(event.kind == .stopped(lastAssistantMessage: "Hi or Hello?"))
}

@Test func notificationCarriesItsTypeAndMessage() throws {
    let event = try decode(
        #"{"session_id":"a","cwd":"/w","hook_event_name":"Notification","message":"Claude needs your permission","notification_type":"permission_prompt"}"#
    )

    #expect(event.kind == .notified(.permissionPrompt, message: "Claude needs your permission"))
}

@Test(arguments: [
    ("SessionStart", HookEvent.Kind.sessionStarted),
    ("SessionEnd", .sessionEnded),
    ("UserPromptSubmit", .promptSubmitted),
    ("PreToolUse", .toolUseStarting),
    ("PostToolUse", .unhandled("PostToolUse")),
])
func simpleEventsAreRecognisedByName(name: String, kind: HookEvent.Kind) throws {
    let event = try decode(#"{"session_id":"a","cwd":"/w","hook_event_name":"\#(name)","reason":"other"}"#)

    #expect(event.kind == kind)
}

@Test func environmentHeadersBecomeTheHostWhateverTheirCase() throws {
    let event = try decode(
        #"{"session_id":"a","cwd":"/w","hook_event_name":"SessionStart","source":"startup"}"#,
        headers: [
            "x-term-program": "vscode",
            "X-Claude-Code-Entrypoint": "cli",
            "x-vscode-pid": "",
            "x-cf-bundle-identifier": "com.microsoft.VSCode",
        ]
    )

    #expect(
        event.host
            == HostEnvironment(
                termProgram: "vscode",
                claudeCodeEntrypoint: "cli",
                bundleIdentifier: "com.microsoft.VSCode"
            )
    )
    #expect(event.host.application == .visualStudioCodeTerminal)
}

@Test func payloadWithoutASessionIsRejected() {
    #expect(throws: HookPayloadDecoder.DecodingFailure.self) {
        try decode(#"{"hook_event_name":"Stop"}"#)
    }
}

@Test func noDecisionIsAnEmptyBody() {
    #expect(HookReplyEncoder.body(for: .noDecision) == nil)
}

@Test func allowAndDenyUseTheDocumentedPermissionRequestShape() throws {
    let allow = try #require(HookReplyEncoder.body(for: .permission(.allow)))
    let deny = try #require(HookReplyEncoder.body(for: .permission(.deny)))

    let allowObject = try #require(try JSONSerialization.jsonObject(with: allow) as? [String: Any])
    let denyObject = try #require(try JSONSerialization.jsonObject(with: deny) as? [String: Any])
    let allowOutput = try #require(allowObject["hookSpecificOutput"] as? [String: Any])
    let denyOutput = try #require(denyObject["hookSpecificOutput"] as? [String: Any])
    #expect(allowOutput["hookEventName"] as? String == "PermissionRequest")
    #expect((allowOutput["decision"] as? [String: Any])?["behavior"] as? String == "allow")
    #expect((denyOutput["decision"] as? [String: Any])?["behavior"] as? String == "deny")
    #expect((denyOutput["decision"] as? [String: Any])?["message"] is String)
}
