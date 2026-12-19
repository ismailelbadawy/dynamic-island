import Domain
import Foundation

/// Finds a track's artwork without asking the player, so the island shows it before the user has allowed
/// Automation: Spotify's public oEmbed endpoint for Spotify tracks, and the iTunes Search API for Music.
///
/// Only the track's catalog ID (Spotify) or its artist and album (Music) leave the Mac, sent to the company
/// that runs the player. See ADR 0003.
enum PublicArtworkLookup {
    /// The oEmbed address for a Spotify URI such as `spotify:track:6rqhFgbbKwnb9MLmUQDhG6`.
    static func spotifyOEmbedURL(forTrackID trackID: String) -> URL? {
        let parts = trackID.split(separator: ":")
        guard parts.count == 3, parts[0] == "spotify", ["track", "episode"].contains(parts[1]),
            parts[2].allSatisfy({ $0.isLetter || $0.isNumber })
        else { return nil }
        var components = URLComponents(string: "https://open.spotify.com/oembed")
        components?.queryItems = [URLQueryItem(name: "url", value: "https://open.spotify.com/\(parts[1])/\(parts[2])")]
        return components?.url
    }

    /// The `thumbnail_url` of an oEmbed answer.
    static func thumbnailURL(fromOEmbed data: Data) -> URL? {
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return secureURL(object?["thumbnail_url"] as? String)
    }

    /// An iTunes Search query for the track's album, or for the song itself when the album is unknown.
    static func iTunesSearchURL(for track: Track) -> URL? {
        guard !track.artist.isEmpty else { return nil }
        let searchesAlbum = !track.album.isEmpty
        let term = [track.artist, searchesAlbum ? track.album : track.title].joined(separator: " ")
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: searchesAlbum ? "album" : "song"),
            URLQueryItem(name: "limit", value: "1"),
        ]
        return components?.url
    }

    /// The first result's artwork, asked for at 600 × 600 instead of the 100 × 100 the answer names.
    static func artworkURL(fromITunesSearch data: Data) -> URL? {
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let first = (object?["results"] as? [[String: Any]])?.first
        let address = (first?["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        return secureURL(address)
    }

    private static func secureURL(_ address: String?) -> URL? {
        guard let address, let url = URL(string: address), url.scheme == "https" else { return nil }
        return url
    }
}
