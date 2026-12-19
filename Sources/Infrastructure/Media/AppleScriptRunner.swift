import AppKit
import CoreServices
import Domain
import Synchronization

/// Runs short AppleScripts against Music and Spotify off the main thread, one at a time.
///
/// Sending Apple Events needs the user's Automation permission. The island asks for it only when the user
/// presses a media control; reading artwork and the launch-time state happens only once it is granted.
final class AppleScriptRunner: Sendable {
    /// How long the permission check may take before the answer counts as "not allowed".
    static let permissionCheckTimeout: DispatchTimeInterval = .seconds(1)

    private let queue = DispatchQueue(label: "com.ismailelbadawy.dynamic.applescript")
    private let permissionQueue = DispatchQueue(
        label: "com.ismailelbadawy.dynamic.automation-permission",
        attributes: .concurrent
    )
    private let checkPermission: @Sendable (MediaPlayer) -> Bool
    private let permissions = Mutex<[MediaPlayer: PermissionCheck]>([:])

    /// `checkPermission` answers, without prompting, whether the user allowed controlling the player. It may
    /// block, and for a running player whose permission was never decided it can block for good.
    init(checkPermission: @escaping @Sendable (MediaPlayer) -> Bool = AppleScriptRunner.systemPermission(for:)) {
        self.checkPermission = checkPermission
    }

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
    ///
    /// The system check can block for good while the permission is undecided, so it never runs on the script
    /// queue (it would stall every later script), it counts as "not allowed" after `permissionCheckTimeout`,
    /// and only one check per player runs at a time. A "yes" is remembered.
    func isAutomationAllowed(for player: MediaPlayer, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        let startsCheck = permissions.withLock { checks -> Bool? in
            switch checks[player] {
            case .allowed: return nil
            case .running: return false
            case .none, .refused:
                checks[player] = .running
                return true
            }
        }
        guard let startsCheck else { return answer(true, to: completion) }
        guard startsCheck else { return answer(false, to: completion) }

        let once = Once()
        permissionQueue.async {
            let isAllowed = self.checkPermission(player)
            self.permissions.withLock { $0[player] = isAllowed ? .allowed : .refused }
            if once.claim() { self.answer(isAllowed, to: completion) }
        }
        permissionQueue.asyncAfter(deadline: .now() + Self.permissionCheckTimeout) {
            if once.claim() { self.answer(false, to: completion) }
        }
    }

    private func answer(_ isAllowed: Bool, to completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        Task { @MainActor in completion(isAllowed) }
    }

    /// The system's answer. Must not run on the main thread: it can block while it talks to the target app.
    static func systemPermission(for player: MediaPlayer) -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: PlayerInfoParser.bundleIdentifier(of: player))
        guard let address = target.aeDesc else { return false }
        return AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, false) == noErr
    }
}

private enum PermissionCheck {
    case running
    case allowed
    case refused
}

/// Lets exactly one of several racing callers through.
private final class Once: Sendable {
    private let isClaimed = Mutex(false)

    func claim() -> Bool {
        isClaimed.withLock { isClaimed in
            defer { isClaimed = true }
            return !isClaimed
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
