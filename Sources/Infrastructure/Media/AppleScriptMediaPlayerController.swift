import Domain

/// Adapter: sends previous, play/pause and next to Music or Spotify through AppleScript.
///
/// The first press asks the user for Automation permission for that player (a macOS prompt).
@MainActor
public struct AppleScriptMediaPlayerController: MediaPlayerController {
    private let runner = AppleScriptRunner()

    public init() {}

    public func send(_ command: MediaCommand, to player: MediaPlayer) {
        runner.run(Self.script(for: command, to: player)) { _ in }
    }

    nonisolated static func script(for command: MediaCommand, to player: MediaPlayer) -> String {
        let verb =
            switch command {
            case .previousTrack: "previous track"
            case .togglePlayPause: "playpause"
            case .nextTrack: "next track"
            }
        return #"tell application "\#(player.scriptingName)" to \#(verb)"#
    }
}
