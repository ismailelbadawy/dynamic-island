import Application
import CoreGraphics
import Domain
import Observation

/// Drives the island: calm chips when nothing waits, a short banner when a question arrives,
/// a "take a number" ticket card on hover, and the media, keep-awake and Claude rows when a hover finds
/// nothing waiting.
@MainActor
@Observable
public final class IslandViewModel {
    public struct Chip: Equatable, Identifiable {
        public let id: SessionID
        public let monogram: String
        public let color: ChipColor
        public let isWaiting: Bool
        /// The session finished its turn without a question: a quiet green mark, no banner.
        public let isFinished: Bool

        public init(id: SessionID, monogram: String, color: ChipColor, isWaiting: Bool, isFinished: Bool = false) {
            self.id = id
            self.monogram = monogram
            self.color = color
            self.isWaiting = isWaiting
            self.isFinished = isFinished
        }
    }

    /// The question at the front of the queue, with who is next in line.
    public struct Ticket: Equatable {
        public let question: Question
        public let session: Session
        public let nextInLine: Session?

        /// Options of a multiple-choice question, shown read-only.
        public var options: [String] {
            if case .choice(let options) = question.kind { return options }
            return []
        }
    }

    /// The short notification shown for a few seconds when a session asks a question.
    public struct Banner: Equatable {
        public let session: Session
        public let questionFirstLine: String

        public init(session: Session, questionFirstLine: String) {
            self.session = session
            self.questionFirstLine = questionFirstLine
        }
    }

    /// One session in the hovered island's session list.
    public struct SessionListItem: Equatable, Identifiable {
        public let session: Session
        public let activity: SessionActivity
        /// What the session waits on, or "Working" / "Done".
        public let detail: String

        public var id: SessionID { session.id }
        public var source: SessionSource { session.source }

        public var chip: Chip {
            Chip(
                id: session.id,
                monogram: session.monogram,
                color: session.color,
                isWaiting: activity == .waiting,
                isFinished: activity == .done
            )
        }
    }

    /// Which rows sit in the hovered island.
    public enum StatusRow: Equatable, CaseIterable {
        case media
        case keepAwake
        case claude
    }

    /// What the island shows; hovering a waiting queue always wins over the banner.
    public enum Presentation: Equatable {
        /// Nothing waits: a grey dot and the number of working sessions, kept small beside the notch.
        case quiet
        /// At least one question waits: the session chips, rings and "N wait" counter.
        case compact
        case banner(Banner)
        /// Hovered with a question waiting: the ticket on top, the media and keep-awake rows under it.
        case ticket(Ticket)
        /// Hovered with nothing waiting: the media, keep-awake and Claude rows.
        case status
    }

    public private(set) var board = SessionBoard() {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var isHovering = false {
        didSet { reportPanelSizeIfChanged() }
    }
    /// The Claude row was clicked with several sessions running: the hovered island lists them.
    public private(set) var isSessionListOpen = false {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var announcement: Question? {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var layout = IslandLayout(notchSize: nil) {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var media = MediaStatus.nothingPlaying(lastTrack: nil) {
        didSet {
            reportPanelSizeIfChanged()
            let artwork = media.track?.artwork
            guard artwork != thumbnailSource else { return }
            thumbnailSource = artwork
            mediaArtwork = artwork.flatMap(ArtworkThumbnail.make(from:))
            mediaAccent = mediaArtwork.flatMap(ArtworkThumbnail.accentColor(of:))
        }
    }
    /// The current track's artwork, decoded once and scaled down to the media row's tile.
    public private(set) var mediaArtwork: CGImage?
    /// The artwork's colour, lifted to read on black; tints the waveform. `nil` without artwork.
    public private(set) var mediaAccent: ArtworkAccent?
    @ObservationIgnored private var thumbnailSource: Artwork?
    public private(set) var keepAwake = KeepAwakeStatus(hold: nil, otherHolderNames: [], preferredDuration: .oneHour)

    /// Called synchronously whenever `panelSize` changes, so the panel resizes before SwiftUI draws the new state.
    @ObservationIgnored public var onPanelSizeChange: ((CGSize) -> Void)?
    @ObservationIgnored private var lastReportedPanelSize: CGSize?

    private let snoozeTicket: SnoozeTicket
    private let openTerminal: OpenTerminal
    private let answerPermission: AnswerPermission
    private let controlMedia: ControlMedia
    private let keepMacAwake: KeepMacAwake
    private let openSessionFromStatus: OpenSessionFromStatus
    private let scheduler: any DelayScheduler
    /// The collapse waiting out `collapseDelay` after the mouse left; a return within it cancels it.
    @ObservationIgnored private var pendingCollapse: (any ScheduledAction)?

    /// How long the island stays open after the mouse leaves, so a brief slip past its edge does not close it.
    public static let collapseDelay: Duration = .milliseconds(400)

    public init(
        store: SessionBoardStore,
        announceNewQuestions: AnnounceNewQuestions,
        snoozeTicket: SnoozeTicket,
        openTerminal: OpenTerminal,
        answerPermission: AnswerPermission,
        mediaStore: MediaStore,
        controlMedia: ControlMedia,
        keepMacAwake: KeepMacAwake,
        openSessionFromStatus: OpenSessionFromStatus,
        scheduler: any DelayScheduler
    ) {
        self.scheduler = scheduler
        self.snoozeTicket = snoozeTicket
        self.openTerminal = openTerminal
        self.answerPermission = answerPermission
        self.controlMedia = controlMedia
        self.keepMacAwake = keepMacAwake
        self.openSessionFromStatus = openSessionFromStatus
        store.subscribe { [weak self] board in
            self?.board = board
        }
        announceNewQuestions.subscribe { [weak self] question in
            self?.announcement = question
        }
        mediaStore.subscribe { [weak self] status in
            self?.media = status
        }
        keepMacAwake.subscribe { [weak self] status in
            self?.keepAwake = status
        }
    }

    /// Every session in start order; the order never changes when sessions start or stop waiting.
    public var chips: [Chip] {
        board.sessions.map { session in
            Chip(
                id: session.id,
                monogram: session.monogram,
                color: session.color,
                isWaiting: board.hasTicket(for: session.id),
                isFinished: board.isFinished(session.id)
            )
        }
    }

    /// Shown in the quiet state, where every session is working.
    public var workingSessionCountLabel: String {
        "\(board.sessions.count)"
    }

    public var waitingCount: Int {
        board.ticketQueue.count
    }

    public var waitingCountLabel: String? {
        waitingCount > 0 ? "\(waitingCount) wait" : nil
    }

    public var frontTicket: Ticket? {
        let queue = board.ticketQueue
        guard let question = queue.first, let session = board.session(withID: question.sessionID) else {
            return nil
        }
        let nextInLine = queue.dropFirst().first.flatMap { board.session(withID: $0.sessionID) }
        return Ticket(question: question, session: session, nextInLine: nextInLine)
    }

    public var presentation: Presentation {
        if isHovering {
            if let ticket = frontTicket { return .ticket(ticket) }
            return .status
        }
        if let banner {
            return .banner(banner)
        }
        return waitingCount > 0 ? .compact : .quiet
    }

    /// True while the full ticket card is open.
    public var isExpanded: Bool {
        if case .ticket = presentation { return true }
        return false
    }

    /// True while the hovered island (the ticket card or the status rows) is open.
    public var isShowingHoveredContent: Bool {
        switch presentation {
        case .ticket, .status: true
        case .quiet, .compact, .banner: false
        }
    }

    /// The rows under the ticket, or on their own when nothing waits. The ticket already covers Claude.
    public var statusRows: [StatusRow] {
        isShowingHoveredContent ? hoveredStatusRows : []
    }

    /// The rows a hover would show right now. The island keeps them laid out while closed, so opening it
    /// only fades them in instead of building them on the first frame of the animation.
    public var hoveredStatusRows: [StatusRow] {
        frontTicket == nil ? [.media, .keepAwake, .claude] : [.media, .keepAwake]
    }

    /// The size a hover would open the island to right now.
    public var hoveredSize: CGSize {
        if showsSessionList {
            return layout.sessionListSize(rowCount: sessionListItems.count)
        }
        guard let ticket = frontTicket else {
            return layout.statusSize(rowCount: hoveredStatusRows.count)
        }
        return layout.ticketSize(
            hasNextInLine: ticket.nextInLine != nil,
            hasOptions: !ticket.options.isEmpty,
            statusRowCount: hoveredStatusRows.count
        )
    }

    /// The banner for the newest question, while it is being announced.
    public var banner: Banner? {
        guard let question = announcement, let session = board.session(withID: question.sessionID) else {
            return nil
        }
        let firstLine = question.text.split(separator: "\n", omittingEmptySubsequences: true).first ?? ""
        return Banner(session: session, questionFirstLine: String(firstLine))
    }

    /// The size the island panel should have right now.
    public var panelSize: CGSize {
        switch presentation {
        case .quiet:
            layout.quietSize(showsMedia: showsMediaOnCompactIsland)
        case .compact:
            layout.compactSize
        case .banner:
            layout.bannerSize
        case .ticket, .status:
            hoveredSize
        }
    }

    /// Tells the island the size of the screen's camera notch, or `nil` when the screen has none.
    public func updateNotchSize(_ notchSize: CGSize?) {
        layout = IslandLayout(notchSize: notchSize)
    }

    public func hoverChanged(_ isHovering: Bool) {
        if isHovering {
            pendingCollapse?.cancel()
            pendingCollapse = nil
            guard !self.isHovering else { return }
            keepMacAwake.refreshOtherHolders()
            self.isHovering = true
            return
        }
        guard self.isHovering, pendingCollapse == nil else { return }
        pendingCollapse = scheduler.schedule(after: Self.collapseDelay) { [weak self] in
            self?.endHover()
        }
    }

    /// Closes the hovered island now, dropping any collapse still waiting.
    private func endHover() {
        pendingCollapse?.cancel()
        pendingCollapse = nil
        isSessionListOpen = false
        isHovering = false
    }

    public func waitingLabel(for ticket: Ticket, at now: ContinuousClock.Instant) -> String {
        WaitingTimeFormatter.label(for: ticket.question.waitingDuration(at: now))
    }

    public func openFrontTicketTerminal() {
        guard let ticket = frontTicket else { return }
        endHover()
        openTerminal.execute(ticket.session.id)
    }

    /// Allows the front ticket's tool, when the island can still answer it.
    public func allowFrontTicket() {
        answerFrontTicket(.allow)
    }

    public func denyFrontTicket() {
        answerFrontTicket(.deny)
    }

    private func answerFrontTicket(_ decision: PermissionDecision) {
        guard let ticket = frontTicket else { return }
        answerPermission.execute(ticket.question.id, decision: decision)
    }

    public func snoozeFrontTicket() {
        guard let ticket = frontTicket else { return }
        snoozeTicket.execute(ticket.question.id)
    }

    // MARK: Status rows

    public func sendMediaCommand(_ command: MediaCommand) {
        controlMedia.execute(command)
    }

    public func toggleKeepAwake() {
        keepMacAwake.toggle()
    }

    public func keepAwake(for duration: KeepAwakeDuration) {
        keepMacAwake.turnOn(for: duration)
    }

    /// The pill lit up: the running hold's duration.
    public func isSelectedKeepAwakeDuration(_ duration: KeepAwakeDuration) -> Bool {
        keepAwake.hold?.duration == duration
    }

    public var keepAwakeLook: KeepAwakeLook {
        if keepAwake.isOn { return .heldByIsland }
        return keepAwake.otherHolderNames.isEmpty ? .off : .heldByAnotherApp
    }

    /// The quiet and compact island show a small cup while the Mac is kept awake, by the island or another app.
    public var showsKeepAwakeOnCompactIsland: Bool {
        keepAwakeLook != .off
    }

    public var compactKeepAwakeAccessibilityLabel: String {
        switch keepAwakeLook {
        case .heldByIsland: "Keeping the Mac awake"
        case .heldByAnotherApp: "Kept awake by \(ListFormatter.joined(keepAwake.otherHolderNames))"
        case .off: ""
        }
    }

    /// Asks macOS again who else keeps the Mac awake, so the closed island's cup stays current.
    public func refreshKeepAwakeHolders() {
        keepMacAwake.refreshOtherHolders()
    }

    public var keepAwakeTitle: String {
        switch keepAwakeLook {
        case .heldByIsland: "Keeping awake"
        case .heldByAnotherApp: "Awake (another app)"
        case .off: "Keep awake"
        }
    }

    public func keepAwakeDetail(at now: ContinuousClock.Instant) -> String {
        if let hold = keepAwake.hold {
            guard let remaining = hold.remaining(at: now) else { return "Until you turn it off" }
            return "\(KeepAwakeTimeFormatter.label(for: remaining)) left"
        }
        guard !keepAwake.otherHolderNames.isEmpty else { return "Off, the Mac sleeps as usual" }
        return "Held by \(ListFormatter.joined(keepAwake.otherHolderNames))"
    }

    /// The track stays on the row when it pauses or its player quits; only a fresh start says "Nothing playing".
    public var mediaTitle: String {
        media.track?.title ?? "Nothing playing"
    }

    public var mediaDetail: String {
        switch media {
        case .playing(let track):
            Self.byline(of: track)
        case .paused(let track):
            "\(Self.byline(of: track)) · Paused"
        case .nothingPlaying(let lastTrack?):
            "Last played in \(lastTrack.player.displayName)"
        case .nothingPlaying(lastTrack: nil):
            "Play something in Music or Spotify"
        }
    }

    private static func byline(of track: Track) -> String {
        track.artist.isEmpty ? track.player.displayName : track.artist
    }

    /// The quiet and compact island show the track's artwork and waveform while a player holds a track,
    /// playing or paused, so pausing never makes the media disappear.
    public var showsMediaOnCompactIsland: Bool {
        switch media {
        case .playing, .paused: true
        case .nothingPlaying: false
        }
    }

    /// The artwork belongs to a track no player holds any more, so the row shows it dimmed.
    public var isMediaArtworkFromClosedPlayer: Bool {
        if case .nothingPlaying = media { return true }
        return false
    }

    public var compactMediaAccessibilityLabel: String {
        guard let track = media.track else { return "" }
        let state = isMediaPlaying ? "Playing" : "Paused"
        return "\(state): \(track.title) by \(Self.byline(of: track))"
    }

    public var isMediaPlaying: Bool {
        if case .playing = media { return true }
        return false
    }

    /// Previous and next make sense only while a player holds a track.
    public var showsSkipControls: Bool {
        if case .nothingPlaying = media { return false }
        return true
    }

    /// With nothing playing, Play needs a player to resume.
    public var canPlayOrPause: Bool {
        media.track != nil
    }

    public var sessionCounts: SessionCounts {
        board.counts
    }

    public var claudeSummary: String {
        let counts = board.counts
        let parts = [(counts.working, "working"), (counts.waiting, "waiting"), (counts.done, "done")]
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)" }
        return parts.isEmpty ? "No sessions" : parts.joined(separator: " · ")
    }

    public var canOpenSessionFromStatus: Bool {
        board.sessionToOpen != nil
    }

    /// With one session the Claude row opens it; with several it lists them, to pick one.
    public func openSessionFromStatusRow() {
        guard canOpenSessionFromStatus else { return }
        if board.sessions.count > 1 {
            isSessionListOpen = true
            return
        }
        endHover()
        openSessionFromStatus.execute()
    }

    /// The Claude row lists the sessions rather than opening one straight away.
    public var claudeRowOpensSessionList: Bool {
        board.sessions.count > 1
    }

    // MARK: Session list

    /// True while the hovered island lists the sessions. A question that starts waiting takes over with its
    /// ticket, and the list closes on its own when fewer than two sessions are left.
    public var showsSessionList: Bool {
        isSessionListOpen && isHovering && frontTicket == nil && board.sessions.count > 1
    }

    /// Waiting sessions first, then finished, then working; start order within each.
    public var allSessionListItems: [SessionListItem] {
        let order: [SessionActivity] = [.waiting, .done, .working]
        return board.sessions
            .map { session in
                let activity = board.activity(of: session.id)
                return SessionListItem(session: session, activity: activity, detail: detail(of: session, activity))
            }
            .enumerated()
            .sorted {
                let left = order.firstIndex(of: $0.element.activity) ?? 0
                let right = order.firstIndex(of: $1.element.activity) ?? 0
                return (left, $0.offset) < (right, $1.offset)
            }
            .map(\.element)
    }

    /// The sessions the list has room for.
    public var sessionListItems: [SessionListItem] {
        Array(allSessionListItems.prefix(IslandLayout.maximumSessionListRows))
    }

    /// The summary under the list's title, counting sessions the list has no room for.
    public var sessionListSummary: String {
        let hidden = board.sessions.count - sessionListItems.count
        return hidden > 0 ? "\(claudeSummary) · \(hidden) more" : claudeSummary
    }

    public func closeSessionList() {
        isSessionListOpen = false
    }

    /// Brings the chosen session's editor or terminal to the front and closes the island.
    public func openSession(_ sessionID: SessionID) {
        endHover()
        openTerminal.execute(sessionID)
    }

    private func detail(of session: Session, _ activity: SessionActivity) -> String {
        switch activity {
        case .working:
            return "Working"
        case .done:
            return "Done"
        case .waiting:
            guard let question = board.questions(askedBy: session.id).first else { return "Waiting" }
            if case .permission(let request, _) = question.kind {
                return "Allow \(request.toolName)?"
            }
            let firstLine = question.text.split(separator: "\n", omittingEmptySubsequences: true).first ?? ""
            return firstLine.isEmpty ? "Waiting" : String(firstLine)
        }
    }

    private func reportPanelSizeIfChanged() {
        let size = panelSize
        guard size != lastReportedPanelSize else { return }
        lastReportedPanelSize = size
        onPanelSizeChange?(size)
    }
}

/// The keep-awake row's cup: yellow while the island holds the Mac awake, orange while only another app does.
public enum KeepAwakeLook: Equatable, Sendable {
    case heldByIsland
    case heldByAnotherApp
    case off
}

/// "Safari", "Safari and caffeinate", "Keynote, Safari and caffeinate".
enum ListFormatter {
    static func joined(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }
}
