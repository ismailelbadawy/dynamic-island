import Domain
import Foundation

/// Glue between the hook server and the use case: decode the request, act on it, encode the answer.
public enum HookRequestHandler {
    public static func make(
        _ handleEvent: @escaping @MainActor @Sendable (HookEvent) async -> HookReply
    ) -> LocalHookServer.Handler {
        { request in
            // A payload the island cannot read is not worth a hook error in the user's transcript.
            guard let event = try? HookPayloadDecoder.decode(request.body, headers: request.headers) else {
                return nil
            }
            let reply = await handleEvent(event)
            return HookReplyEncoder.body(for: reply)
        }
    }
}
