/// Every player's latest state, and the rule for which one the media row shows.
public struct MediaBoard: Equatable, Sendable {
    private var states: [MediaPlayer: PlayerState] = [:]
    /// Players in the order they last reported a track, most recent last.
    private var recency: [MediaPlayer] = []
    /// The last track any player reported, kept after it stops for "Nothing playing · Last: …".
    public private(set) var lastTrack: Track?

    public init() {}

    /// Records a player's new state. A track that comes back without artwork keeps the artwork already known,
    /// and a player that stops while it keeps running keeps its track as paused, so pausing or stopping never
    /// loses what was playing. Only quitting the player takes its track off the row.
    public mutating func update(_ player: MediaPlayer, to state: PlayerState) {
        let state = keepingKnownTrack(keepingKnownArtwork(state, of: player), of: player)
        states[player] = state
        guard let track = state.track else { return }
        recency.removeAll { $0 == player }
        recency.append(player)
        lastTrack = track
    }

    /// The most recently active playing player wins; otherwise the most recently active paused one.
    public var status: MediaStatus {
        let newestFirst = recency.reversed().compactMap { states[$0] }
        for state in newestFirst {
            if case .playing(let track) = state { return .playing(track) }
        }
        for state in newestFirst {
            if case .paused(let track) = state { return .paused(track) }
        }
        return .nothingPlaying(lastTrack: lastTrack)
    }

    private func keepingKnownTrack(_ state: PlayerState, of player: MediaPlayer) -> PlayerState {
        guard state == .stopped, let known = states[player]?.track else { return state }
        return .paused(known)
    }

    private func keepingKnownArtwork(_ state: PlayerState, of player: MediaPlayer) -> PlayerState {
        guard var track = state.track, track.artwork == nil,
            let known = states[player]?.track ?? (lastTrack?.player == player ? lastTrack : nil),
            known.isSameTrack(as: track)
        else { return state }
        track.artwork = known.artwork
        switch state {
        case .playing: return .playing(track)
        case .paused: return .paused(track)
        case .stopped, .closed: return state
        }
    }
}
