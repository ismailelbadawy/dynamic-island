import Domain

/// Reads the track announcements Music and Spotify post as distributed notifications.
///
/// Both send `Name`, `Artist`, `Album` and `Player State` ("Playing", "Paused" or "Stopped") in `userInfo`;
/// Spotify also sends the track's `Track ID` (a `spotify:` URI).
public enum PlayerInfoParser {
    public static func notificationName(of player: MediaPlayer) -> String {
        switch player {
        case .music: "com.apple.Music.playerInfo"
        case .spotify: "com.spotify.client.PlaybackStateChanged"
        }
    }

    public static func bundleIdentifier(of player: MediaPlayer) -> String {
        switch player {
        case .music: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }

    public static func state(from userInfo: [AnyHashable: Any], of player: MediaPlayer) -> PlayerState {
        state(
            playerState: userInfo["Player State"] as? String,
            title: userInfo["Name"] as? String,
            artist: userInfo["Artist"] as? String,
            album: userInfo["Album"] as? String,
            of: player
        )
    }

    /// Spotify's URI for the announced track, used to find its artwork without asking Spotify.
    public static func catalogID(from userInfo: [AnyHashable: Any]) -> String? {
        userInfo["Track ID"] as? String
    }

    /// Also used for the answer to the launch-time AppleScript query, whose state is lower case.
    public static func state(
        playerState: String?,
        title: String?,
        artist: String?,
        album: String? = nil,
        of player: MediaPlayer
    ) -> PlayerState {
        guard let title, !title.isEmpty else { return .stopped }
        let track = Track(title: title, artist: artist ?? "", album: album ?? "", player: player)
        switch playerState?.lowercased() {
        case "playing": return .playing(track)
        case "paused": return .paused(track)
        default: return .stopped
        }
    }
}
