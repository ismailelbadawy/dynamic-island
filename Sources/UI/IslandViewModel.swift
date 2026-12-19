import Application
import CoreGraphics
import Domain
import Observation

/// Drives the island: calm chips when nothing waits, a short banner when a question arrives,
/// and a "take a number" ticket card on hover.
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

    /// What the island shows; hovering a waiting queue always wins over the banner.
    public enum Presentation: Equatable {
        /// Nothing waits: a grey dot and the number of working sessions, kept small beside the notch.
        case quiet
        /// At least one question waits: the session chips, rings and "N wait" counter.
        case compact
        case banner(Banner)
        case ticket(Ticket)
    }

    public private(set) var board = SessionBoard() {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var isHovering = false {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var announcement: Question? {
        didSet { reportPanelSizeIfChanged() }
    }
    public private(set) var layout = IslandLayout(notchSize: nil) {
        didSet { reportPanelSizeIfChanged() }
    }

    /// Called synchronously whenever `panelSize` changes, so the panel resizes before SwiftUI draws the new state.
    @ObservationIgnored public var onPanelSizeChange: ((CGSize) -> Void)?
    @ObservationIgnored private var lastReportedPanelSize: CGSize?

    private let snoozeTicket: SnoozeTicket
    private let openTerminal: OpenTerminal
    private let answerPermission: AnswerPermission

    public init(
        store: SessionBoardStore,
        announceNewQuestions: AnnounceNewQuestions,
        snoozeTicket: SnoozeTicket,
        openTerminal: OpenTerminal,
        answerPermission: AnswerPermission
    ) {
        self.snoozeTicket = snoozeTicket
        self.openTerminal = openTerminal
        self.answerPermission = answerPermission
        store.subscribe { [weak self] board in
            self?.board = board
        }
        announceNewQuestions.subscribe { [weak self] question in
            self?.announcement = question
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
        if isHovering, let ticket = frontTicket {
            return .ticket(ticket)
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

    private var banner: Banner? {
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
            layout.quietSize
        case .compact:
            layout.compactSize
        case .banner:
            layout.bannerSize
        case .ticket(let ticket):
            layout.ticketSize(hasNextInLine: ticket.nextInLine != nil, hasOptions: !ticket.options.isEmpty)
        }
    }

    /// Tells the island the size of the screen's camera notch, or `nil` when the screen has none.
    public func updateNotchSize(_ notchSize: CGSize?) {
        layout = IslandLayout(notchSize: notchSize)
    }

    public func hoverChanged(_ isHovering: Bool) {
        self.isHovering = isHovering
    }

    public func waitingLabel(for ticket: Ticket, at now: ContinuousClock.Instant) -> String {
        WaitingTimeFormatter.label(for: ticket.question.waitingDuration(at: now))
    }

    public func openFrontTicketTerminal() {
        guard let ticket = frontTicket else { return }
        isHovering = false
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

    private func reportPanelSizeIfChanged() {
        let size = panelSize
        guard size != lastReportedPanelSize else { return }
        lastReportedPanelSize = size
        onPanelSizeChange?(size)
    }
}
