import Application
import CoreGraphics
import Domain
import Foundation
import ImageIO
import Testing

@MainActor
final class SpyTerminalNavigator: TerminalNavigator {
    private(set) var shownSessions: [SessionID] = []

    func showTerminal(for session: Session) {
        shownSessions.append(session.id)
    }
}

enum Fixture {
    static let start = ContinuousClock.now

    static let api = Session(
        id: SessionID("api"),
        name: "api",
        monogram: "A",
        color: ChipColor(hex: 0xF6C7A8),
        workingDirectory: "/Users/me/Dev/api",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
    static let web = Session(
        id: SessionID("web"),
        name: "web",
        monogram: "W",
        color: ChipColor(hex: 0x8F86E8),
        workingDirectory: "/Users/me/Dev/web",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
    static let docs = Session(
        id: SessionID("docs"),
        name: "docs",
        monogram: "D",
        color: ChipColor(hex: 0x6F6B66),
        workingDirectory: "/Users/me/Dev/docs",
        host: HostEnvironment(termProgram: "Apple_Terminal")
    )
    static let webQuestion = Question(
        id: QuestionID("web-1"),
        sessionID: web.id,
        text: "Which auth provider should I use: OAuth or magic link?",
        askedAt: start + .seconds(10)
    )
    static let apiQuestion = Question(
        id: QuestionID("api-1"),
        sessionID: api.id,
        text: "Should I add a database migration for the new users table, or alter the existing one?",
        askedAt: start + .seconds(25)
    )

    @MainActor
    static func storeWithStartedSessions() -> SessionBoardStore {
        let store = SessionBoardStore()
        store.update { board in
            for session in [api, web, docs] {
                board.start(session)
            }
        }
        return store
    }

    @MainActor
    static func ask(_ questions: Question..., in store: SessionBoardStore) {
        store.update { board in
            for question in questions {
                board.ask(question)
            }
        }
    }
}

/// A scheduler whose time only moves when a test advances it.
@MainActor
final class ManualScheduler: DelayScheduler {
    private final class Entry: ScheduledAction {
        let dueAt: Duration
        let action: @MainActor () -> Void
        var isCancelled = false

        init(dueAt: Duration, action: @escaping @MainActor () -> Void) {
            self.dueAt = dueAt
            self.action = action
        }

        func cancel() {
            isCancelled = true
        }
    }

    private(set) var now: Duration = .zero
    private var entries: [Entry] = []

    func schedule(after delay: Duration, _ action: @escaping @MainActor () -> Void) -> any ScheduledAction {
        let entry = Entry(dueAt: now + delay, action: action)
        entries.append(entry)
        return entry
    }

    func advance(by duration: Duration) {
        now += duration
        let due = entries.filter { !$0.isCancelled && $0.dueAt <= now }
        entries.removeAll { $0.isCancelled || $0.dueAt <= now }
        for entry in due {
            entry.action()
        }
    }
}

@MainActor
final class SpyMediaPlayerController: MediaPlayerController {
    private(set) var sent: [(MediaCommand, MediaPlayer)] = []

    func send(_ command: MediaCommand, to player: MediaPlayer) {
        sent.append((command, player))
    }
}

@MainActor
final class StubSleepPreventer: SleepPreventer {
    var grants = true
    private(set) var isPreventingSleep = false

    func preventSleep() -> Bool {
        isPreventingSleep = grants
        return grants
    }

    func allowSleep() {
        isPreventingSleep = false
    }
}

@MainActor
final class StubPowerAssertionMonitor: PowerAssertionMonitor {
    var records: [PowerAssertionRecord] = []

    func assertionsHeldByOtherProcesses() -> [PowerAssertionRecord] {
        records
    }
}

extension Fixture {
    /// A square, solid-colour PNG, as large as real album art.
    static func pngArtwork(side: Int) throws -> Artwork {
        let context = try #require(
            CGContext(
                data: nil,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.setFillColor(CGColor(red: 0.9, green: 0.4, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return Artwork(imageData: [UInt8](data as Data))
    }
}
