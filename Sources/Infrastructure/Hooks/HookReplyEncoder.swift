import Domain
import Foundation

/// Writes the island's answer in the JSON format Claude Code reads from hooks.
public enum HookReplyEncoder {
    static let denialMessage = "The user denied this from DynamicIsland."

    /// `nil` means an empty body: success with nothing to say.
    public static func body(for reply: HookReply) -> Data? {
        switch reply {
        case .noDecision:
            return nil
        case .permission(let decision):
            var decisionObject: [OrderedJSON.Member] = [
                .init("behavior", .string(decision == .allow ? "allow" : "deny"))
            ]
            if decision == .deny {
                decisionObject.append(.init("message", .string(denialMessage)))
            }
            let reply = OrderedJSON.object([
                .init(
                    "hookSpecificOutput",
                    .object([
                        .init("hookEventName", .string("PermissionRequest")),
                        .init("decision", .object(decisionObject)),
                    ])
                )
            ])
            return reply.serialized()
        }
    }
}
