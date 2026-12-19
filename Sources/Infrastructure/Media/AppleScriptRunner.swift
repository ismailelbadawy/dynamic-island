import AppKit
import CoreServices
import Domain

/// Runs short AppleScripts against Music and Spotify off the main thread, one at a time.
///
/// Sending Apple Events needs the user's Automation permission. The island asks for it only when the user
/// presses a media control; reading artwork and the launch-time state happens only once it is granted.
final class AppleScriptRunner: Sendable {
    private let queue = DispatchQueue(label: "com.ismailelbadawy.dynamic.applescript")

    /// Runs `source` and hands its result (or `nil` on any failure) back on the main actor.
    func run(_ source: String, completion: @escaping @MainActor @Sendable (NSAppleEventDescriptor?) -> Void) {
        queue.async {
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            let sendableResult = UncheckedDescriptor(descriptor: error == nil ? result : nil)
            Task { @MainActor in
                completion(sendableResult.descriptor)
            }
        }
    }

    /// Checks, without prompting, whether the user already allowed the island to control `player`.
    func isAutomationAllowed(for player: MediaPlayer, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        queue.async {
            let target = NSAppleEventDescriptor(bundleIdentifier: PlayerInfoParser.bundleIdentifier(of: player))
            guard let address = target.aeDesc else {
                Task { @MainActor in completion(false) }
                return
            }
            // Must not run on the main thread: it can block while it talks to the target app.
            let status = AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, false)
            Task { @MainActor in completion(status == noErr) }
        }
    }
}

/// `NSAppleEventDescriptor` is immutable once returned, so handing it to the main actor is safe.
private struct UncheckedDescriptor: @unchecked Sendable {
    let descriptor: NSAppleEventDescriptor?
}

extension MediaPlayer {
    /// The name AppleScript's `tell application` uses.
    var scriptingName: String {
        switch self {
        case .music: "Music"
        case .spotify: "Spotify"
        }
    }

    /// AppleScript that names the current track's catalog ID: Spotify's URI, nothing for Music.
    var currentTrackIDExpression: String {
        switch self {
        case .music: #""""#
        case .spotify: "id of current track"
        }
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: PlayerInfoParser.bundleIdentifier(of: self))
            .isEmpty
    }
}
