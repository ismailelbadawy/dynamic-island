/// How long the island keeps the Mac awake once the user turns it on.
public enum KeepAwakeDuration: Equatable, Sendable, CaseIterable {
    case oneHour
    case fourHours
    case indefinitely

    /// `nil` means until the user turns it off.
    public var length: Duration? {
        switch self {
        case .oneHour: .seconds(60 * 60)
        case .fourHours: .seconds(4 * 60 * 60)
        case .indefinitely: nil
        }
    }

    public var label: String {
        switch self {
        case .oneHour: "1 h"
        case .fourHours: "4 h"
        case .indefinitely: "∞"
        }
    }
}

/// The island's own keep-awake: when it started and for how long.
public struct KeepAwakeHold: Equatable, Sendable {
    public let duration: KeepAwakeDuration
    public let startedAt: ContinuousClock.Instant

    public init(duration: KeepAwakeDuration, startedAt: ContinuousClock.Instant) {
        self.duration = duration
        self.startedAt = startedAt
    }

    public var endsAt: ContinuousClock.Instant? {
        duration.length.map { startedAt + $0 }
    }

    /// Time left at `now`, or `nil` for a hold without an end.
    public func remaining(at now: ContinuousClock.Instant) -> Duration? {
        endsAt.map { max(.zero, $0 - now) }
    }
}

/// One power assertion that some process holds, as macOS lists them.
public struct PowerAssertionRecord: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Keeps the Mac from idle sleep (`caffeinate -i`, apps that download or render).
        case preventsSystemSleep
        /// Keeps the display on (`caffeinate -d`, video players, presentations).
        case preventsDisplaySleep
        /// Anything else, such as "user is active" or background-task assertions.
        case other
    }

    public let processID: Int32
    public let processName: String
    /// The app's name when the process is an app with a Dock icon, `nil` for daemons and command-line tools.
    public let applicationName: String?
    public let kind: Kind

    public init(processID: Int32, processName: String, applicationName: String?, kind: Kind) {
        self.processID = processID
        self.processName = processName
        self.applicationName = applicationName
        self.kind = kind
    }

    /// Whether this assertion means "something the user started keeps the Mac awake".
    ///
    /// macOS daemons always hold some assertions (powerd keeps the Mac awake while the display is on), so
    /// only apps the user sees and the `caffeinate` tool count.
    public var keepsMacAwakeForTheUser: Bool {
        guard kind != .other else { return false }
        return applicationName != nil || processName == "caffeinate"
    }

    /// The name shown on the island.
    public var holderName: String {
        applicationName ?? processName
    }
}

/// Port: holds or releases the island's own "don't sleep" assertion.
@MainActor
public protocol SleepPreventer {
    /// Returns `false` when macOS refused the assertion.
    func preventSleep() -> Bool
    func allowSleep()
}

/// Port: lists the power assertions that other processes hold right now.
@MainActor
public protocol PowerAssertionMonitor {
    func assertionsHeldByOtherProcesses() -> [PowerAssertionRecord]
}
