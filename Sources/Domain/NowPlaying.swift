/// A media app the island can read and control.
///
/// Since macOS 15.4 third-party apps can't read the system-wide Now Playing info, so the island
/// listens to the two players that announce their tracks themselves (see ADR 0002).
public enum MediaPlayer: String, Sendable, CaseIterable {
    case music
    case spotify

    public var displayName: String {
        switch self {
        case .music: "Music"
        case .spotify: "Spotify"
        }
    }
}

/// The picture of an album or single, as encoded image bytes (PNG, JPEG or TIFF).
public struct Artwork: Equatable, Sendable {
    public let imageData: [UInt8]

    public init(imageData: [UInt8]) {
        self.imageData = imageData
    }
}

/// One song or episode in one player.
public struct Track: Equatable, Sendable {
    public let title: String
    public let artist: String
    /// The album or show, used to find artwork when the player can't be asked for it. Empty when unknown.
    public let album: String
    public let player: MediaPlayer
    public var artwork: Artwork?

    public init(title: String, artist: String, album: String = "", player: MediaPlayer, artwork: Artwork? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.player = player
        self.artwork = artwork
    }

    /// Two reports describe the same track when everything but the (slowly loading) artwork matches.
    public func isSameTrack(as other: Track) -> Bool {
        title == other.title && artist == other.artist && player == other.player
    }
}

/// What one player last said about itself.
public enum PlayerState: Equatable, Sendable {
    case playing(Track)
    case paused(Track)
    /// Still running but stopped, for example at the end of its queue. It can resume where it was.
    case stopped
    /// Quit, or not running.
    case closed

    public var track: Track? {
        switch self {
        case .playing(let track), .paused(let track): track
        case .stopped, .closed: nil
        }
    }
}

/// A playback control on the media row.
public enum MediaCommand: Equatable, Sendable {
    case previousTrack
    case togglePlayPause
    case nextTrack
}

/// What the media row shows: the track in front, or "Nothing playing" with the last one heard.
public enum MediaStatus: Equatable, Sendable {
    case playing(Track)
    case paused(Track)
    case nothingPlaying(lastTrack: Track?)

    public var track: Track? {
        switch self {
        case .playing(let track), .paused(let track): track
        case .nothingPlaying(let lastTrack): lastTrack
        }
    }
}

/// Port: tells the island whenever a player starts, pauses, stops or changes track.
@MainActor
public protocol NowPlayingSource {
    /// Starts listening; `onChange` is called on the main actor with each player's new state.
    func start(onChange: @escaping @MainActor (MediaPlayer, PlayerState) -> Void)
}

/// Port: sends playback controls to a player.
@MainActor
public protocol MediaPlayerController {
    func send(_ command: MediaCommand, to player: MediaPlayer)
}
