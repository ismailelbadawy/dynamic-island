import Domain
import Foundation
import IOKit.pwr_mgt
import Testing

@testable import Infrastructure

@Test func musicAnnouncementBecomesAPlayingTrack() {
    let userInfo: [AnyHashable: Any] = ["Name": "Slow Tide", "Artist": "Mira Okafor", "Player State": "Playing"]

    #expect(
        PlayerInfoParser.state(from: userInfo, of: .music)
            == .playing(Track(title: "Slow Tide", artist: "Mira Okafor", player: .music))
    )
}

@Test func spotifyPauseKeepsTheTrack() {
    let userInfo: [AnyHashable: Any] = ["Name": "Episode 12", "Artist": "Night Shift", "Player State": "Paused"]

    #expect(PlayerInfoParser.state(from: userInfo, of: .spotify).track?.title == "Episode 12")
}

@Test func stoppedOrUntitledAnnouncementsMeanStopped() {
    #expect(PlayerInfoParser.state(from: ["Player State": "Stopped"], of: .music) == .stopped)
    #expect(PlayerInfoParser.state(from: ["Name": "", "Player State": "Playing"], of: .music) == .stopped)
}

@Test func announcementsCarryTheAlbumAndSpotifysTrackID() {
    let userInfo: [AnyHashable: Any] = [
        "Name": "Slow Tide", "Artist": "Mira Okafor", "Album": "Harbour", "Player State": "Paused",
        "Track ID": "spotify:track:6rqhFgbbKwnb9MLmUQDhG6",
    ]

    #expect(PlayerInfoParser.state(from: userInfo, of: .spotify).track?.album == "Harbour")
    #expect(PlayerInfoParser.catalogID(from: userInfo) == "spotify:track:6rqhFgbbKwnb9MLmUQDhG6")
    #expect(PlayerInfoParser.catalogID(from: [:]) == nil)
}

@Test func spotifyArtworkIsFoundThroughOEmbedForTracksAndEpisodes() throws {
    let track = try #require(PublicArtworkLookup.spotifyOEmbedURL(forTrackID: "spotify:track:6rqhFgbbKwnb9MLmUQDhG6"))
    #expect(
        track.absoluteString
            == "https://open.spotify.com/oembed?url=https://open.spotify.com/track/6rqhFgbbKwnb9MLmUQDhG6"
    )
    #expect(
        PublicArtworkLookup.spotifyOEmbedURL(forTrackID: "spotify:episode:abc123")?.absoluteString.hasSuffix(
            "/episode/abc123"
        ) == true
    )
    #expect(PublicArtworkLookup.spotifyOEmbedURL(forTrackID: "spotify:local:Artist:Album:Song:200") == nil)
    #expect(PublicArtworkLookup.spotifyOEmbedURL(forTrackID: "spotify:track:../../evil") == nil)

    let answer = Data(#"{"title":"Slow Tide","thumbnail_url":"https://i.scdn.co/image/ab67616d00001e02"}"#.utf8)
    #expect(PublicArtworkLookup.thumbnailURL(fromOEmbed: answer)?.host == "i.scdn.co")
    #expect(PublicArtworkLookup.thumbnailURL(fromOEmbed: Data(#"{"thumbnail_url":"http://x.test/a.jpg"}"#.utf8)) == nil)
}

@Test func musicArtworkIsFoundThroughTheITunesSearchAtLargeSize() throws {
    let album = Track(title: "Slow Tide", artist: "Mira Okafor", album: "Harbour", player: .music)
    let url = try #require(PublicArtworkLookup.iTunesSearchURL(for: album))
    let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
    #expect(url.host == "itunes.apple.com")
    #expect(query.contains(URLQueryItem(name: "term", value: "Mira Okafor Harbour")))
    #expect(query.contains(URLQueryItem(name: "entity", value: "album")))

    let single = Track(title: "Slow Tide", artist: "Mira Okafor", player: .music)
    let singleQuery = try #require(
        PublicArtworkLookup.iTunesSearchURL(for: single).flatMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems
        }
    )
    #expect(singleQuery.contains(URLQueryItem(name: "term", value: "Mira Okafor Slow Tide")))
    #expect(singleQuery.contains(URLQueryItem(name: "entity", value: "song")))
    #expect(PublicArtworkLookup.iTunesSearchURL(for: Track(title: "Untitled", artist: "", player: .music)) == nil)

    let answer = Data(
        #"{"resultCount":1,"results":[{"artworkUrl100":"https://is1-ssl.mzstatic.com/image/thumb/a/100x100bb.jpg"}]}"#
            .utf8
    )
    #expect(
        PublicArtworkLookup.artworkURL(fromITunesSearch: answer)?.absoluteString
            == "https://is1-ssl.mzstatic.com/image/thumb/a/600x600bb.jpg"
    )
    #expect(PublicArtworkLookup.artworkURL(fromITunesSearch: Data(#"{"resultCount":0,"results":[]}"#.utf8)) == nil)
}

@Test func launchQueryAnswerIsLowerCase() {
    let state = PlayerInfoParser.state(playerState: "playing", title: "Slow Tide", artist: nil, of: .music)

    #expect(state == .playing(Track(title: "Slow Tide", artist: "", player: .music)))
}

@Test func controlScriptsNameThePlayerAndTheCommand() {
    #expect(
        AppleScriptMediaPlayerController.script(for: .nextTrack, to: .spotify)
            == #"tell application "Spotify" to next track"#
    )
    #expect(
        AppleScriptMediaPlayerController.script(for: .togglePlayPause, to: .music)
            == #"tell application "Music" to playpause"#
    )
}

@Test func assertionTypesMapToWhatTheyKeepAwake() {
    #expect(
        IOKitPowerAssertionMonitor.kind(ofAssertionType: kIOPMAssertionTypePreventUserIdleSystemSleep)
            == .preventsSystemSleep
    )
    #expect(
        IOKitPowerAssertionMonitor.kind(ofAssertionType: kIOPMAssertionTypePreventUserIdleDisplaySleep)
            == .preventsDisplaySleep
    )
    #expect(IOKitPowerAssertionMonitor.kind(ofAssertionType: "UserIsActive") == .other)
    #expect(IOKitPowerAssertionMonitor.kind(ofAssertionType: nil) == .other)
}
