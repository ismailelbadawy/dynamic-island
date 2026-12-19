import AppKit
import Domain

/// Adapter: follows Music and Spotify through the track notifications they post, with no permission prompt.
///
/// The notifications carry no artwork and arrive only on changes. Each new track's artwork comes from the
/// player once the user has allowed Automation, and from a public lookup before that (see ADR 0003). With
/// Automation the adapter also asks each running player for its current track at launch. Quitting a player
/// reports it as closed.
@MainActor
public final class PlayerNotificationNowPlayingSource: NowPlayingSource {
    private let runner = AppleScriptRunner()
    private let artworkLoader: ArtworkLoader
    private var onChange: (@MainActor (MediaPlayer, PlayerState) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var latestStates: [MediaPlayer: PlayerState] = [:]

    public init() {
        artworkLoader = ArtworkLoader(runner: runner)
    }

    public func start(onChange: @escaping @MainActor (MediaPlayer, PlayerState) -> Void) {
        self.onChange = onChange
        for player in MediaPlayer.allCases {
            observeTrackChanges(of: player)
            readCurrentState(of: player)
        }
        observeQuittingPlayers()
    }

    private func observeTrackChanges(of player: MediaPlayer) {
        let observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(PlayerInfoParser.notificationName(of: player)),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let userInfo = notification.userInfo ?? [:]
            let state = PlayerInfoParser.state(from: userInfo, of: player)
            let catalogID = PlayerInfoParser.catalogID(from: userInfo)
            MainActor.assumeIsolated {
                self?.report(state, of: player, catalogID: catalogID)
            }
        }
        observers.append(observer)
    }

    private func observeQuittingPlayers() {
        let observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleIdentifier = application?.bundleIdentifier
            MainActor.assumeIsolated {
                guard
                    let player = MediaPlayer.allCases.first(where: {
                        PlayerInfoParser.bundleIdentifier(of: $0) == bundleIdentifier
                    })
                else { return }
                self?.report(.closed, of: player)
            }
        }
        observers.append(observer)
    }

    /// At launch nothing has been announced yet; ask players that are already running, if allowed.
    private func readCurrentState(of player: MediaPlayer) {
        guard player.isRunning else { return }
        runner.isAutomationAllowed(for: player) { [weak self] isAllowed in
            guard isAllowed, let self else { return }
            let script = """
                tell application "\(player.scriptingName)"
                    if player state is stopped then return {"stopped", "", "", "", ""}
                    return {player state as text, name of current track, artist of current track, ¬
                        album of current track, \(player.currentTrackIDExpression)}
                end tell
                """
            self.runner.run(script) { [weak self] result in
                guard let result, result.numberOfItems == 5 else { return }
                let state = PlayerInfoParser.state(
                    playerState: result.atIndex(1)?.stringValue,
                    title: result.atIndex(2)?.stringValue,
                    artist: result.atIndex(3)?.stringValue,
                    album: result.atIndex(4)?.stringValue,
                    of: player
                )
                let catalogID = result.atIndex(5)?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
                self?.report(state, of: player, catalogID: catalogID)
            }
        }
    }

    private func report(_ state: PlayerState, of player: MediaPlayer, catalogID: String? = nil) {
        latestStates[player] = state
        onChange?(player, state)
        guard let track = state.track else { return }
        artworkLoader.loadArtwork(for: track, catalogID: catalogID) { [weak self] artwork in
            self?.attach(artwork, to: track, of: player)
        }
    }

    /// Artwork arrives late; it only applies if the player still shows the same track.
    private func attach(_ artwork: Artwork, to track: Track, of player: MediaPlayer) {
        guard let latest = latestStates[player], var current = latest.track, current.isSameTrack(as: track) else {
            return
        }
        current.artwork = artwork
        switch latest {
        case .playing: report(.playing(current), of: player)
        case .paused: report(.paused(current), of: player)
        case .stopped, .closed: break
        }
    }
}

/// Fetches a track's artwork. With Automation allowed, Music hands over the image bytes and Spotify a URL;
/// without it, or when the player has none, a public lookup finds it.
@MainActor
final class ArtworkLoader {
    private let runner: AppleScriptRunner
    private var lastRequested: Track?

    init(runner: AppleScriptRunner) {
        self.runner = runner
    }

    func loadArtwork(for track: Track, catalogID: String?, completion: @escaping @MainActor (Artwork) -> Void) {
        // Play/pause notifications repeat the same track; fetch its artwork once.
        if let lastRequested, lastRequested.isSameTrack(as: track) { return }
        lastRequested = track
        let player = track.player
        let lookUp: @MainActor () -> Void = { [weak self] in
            self?.lookUpPublicArtwork(for: track, catalogID: catalogID, completion: completion)
        }
        runner.isAutomationAllowed(for: player) { [weak self] isAllowed in
            guard let self else { return }
            guard isAllowed else { return lookUp() }
            switch player {
            case .music: self.loadMusicArtwork(orElse: lookUp, completion: completion)
            case .spotify: self.loadSpotifyArtwork(orElse: lookUp, completion: completion)
            }
        }
    }

    private func lookUpPublicArtwork(
        for track: Track,
        catalogID: String?,
        completion: @escaping @MainActor (Artwork) -> Void
    ) {
        Task {
            let imageURL: URL?
            switch track.player {
            case .spotify:
                guard let catalogID, let oEmbed = PublicArtworkLookup.spotifyOEmbedURL(forTrackID: catalogID),
                    let answer = await Self.download(oEmbed)
                else { return }
                imageURL = PublicArtworkLookup.thumbnailURL(fromOEmbed: answer)
            case .music:
                guard let search = PublicArtworkLookup.iTunesSearchURL(for: track),
                    let answer = await Self.download(search)
                else { return }
                imageURL = PublicArtworkLookup.artworkURL(fromITunesSearch: answer)
            }
            guard let imageURL, let image = await Self.download(imageURL) else { return }
            completion(Artwork(imageData: [UInt8](image)))
        }
    }

    private static func download(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("DynamicIsland", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty
        else { return nil }
        return data
    }

    private func loadMusicArtwork(
        orElse lookUp: @escaping @MainActor () -> Void,
        completion: @escaping @MainActor (Artwork) -> Void
    ) {
        let script = """
            tell application "Music"
                if (count of artworks of current track) is 0 then return missing value
                return raw data of artwork 1 of current track
            end tell
            """
        runner.run(script) { result in
            let data = result?.data ?? Data()
            guard !data.isEmpty else { return lookUp() }
            completion(Artwork(imageData: [UInt8](data)))
        }
    }

    private func loadSpotifyArtwork(
        orElse lookUp: @escaping @MainActor () -> Void,
        completion: @escaping @MainActor (Artwork) -> Void
    ) {
        runner.run(#"tell application "Spotify" to return artwork url of current track"#) { result in
            guard let address = result?.stringValue, let url = URL(string: address), url.scheme == "https" else {
                return lookUp()
            }
            Task {
                guard let data = await Self.download(url) else { return lookUp() }
                completion(Artwork(imageData: [UInt8](data)))
            }
        }
    }
}
