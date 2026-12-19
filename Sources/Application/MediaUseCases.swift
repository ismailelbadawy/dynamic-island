import Domain

/// Holds the one shared `MediaBoard` and tells subscribers whenever what the media row shows changes.
@MainActor
public final class MediaStore {
    public private(set) var board = MediaBoard()
    private var subscribers: [(MediaStatus) -> Void] = []

    public init() {}

    /// Calls `subscriber` now with the current status and again after every change.
    public func subscribe(_ subscriber: @escaping (MediaStatus) -> Void) {
        subscribers.append(subscriber)
        subscriber(board.status)
    }

    public func update(_ player: MediaPlayer, to state: PlayerState) {
        let before = board.status
        board.update(player, to: state)
        let after = board.status
        guard after != before else { return }
        for subscriber in subscribers {
            subscriber(after)
        }
    }
}

/// Use case: keep the media row in step with the players.
@MainActor
public struct WatchNowPlaying {
    private let source: any NowPlayingSource
    private let store: MediaStore

    public init(source: any NowPlayingSource, store: MediaStore) {
        self.source = source
        self.store = store
    }

    public func start() {
        let store = store
        source.start { player, state in
            store.update(player, to: state)
        }
    }
}

/// Use case: previous, play/pause and next on the media row, sent to the player the row shows.
@MainActor
public struct ControlMedia {
    private let store: MediaStore
    private let controller: any MediaPlayerController

    public init(store: MediaStore, controller: any MediaPlayerController) {
        self.store = store
        self.controller = controller
    }

    public func execute(_ command: MediaCommand) {
        switch store.board.status {
        case .playing(let track), .paused(let track):
            controller.send(command, to: track.player)
        case .nothingPlaying(let lastTrack):
            // With nothing playing the row offers only Play, which resumes the last player heard.
            guard command == .togglePlayPause, let lastTrack else { return }
            controller.send(.togglePlayPause, to: lastTrack.player)
        }
    }
}
