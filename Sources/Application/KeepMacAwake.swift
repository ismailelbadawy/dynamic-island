import Domain

/// What the keep-awake row shows.
public struct KeepAwakeStatus: Equatable, Sendable {
    /// The island's own hold, while it keeps the Mac awake.
    public let hold: KeepAwakeHold?
    /// Apps (and `caffeinate`) that keep the Mac awake besides the island, in a stable order.
    public let otherHolderNames: [String]
    /// The duration the switch turns on with: the one last used, 1 h at first.
    public let preferredDuration: KeepAwakeDuration

    public init(hold: KeepAwakeHold?, otherHolderNames: [String], preferredDuration: KeepAwakeDuration) {
        self.hold = hold
        self.otherHolderNames = otherHolderNames
        self.preferredDuration = preferredDuration
    }

    public var isOn: Bool { hold != nil }
}

/// Use case: the island's keep-awake switch and timer pills, and who else keeps the Mac awake.
@MainActor
public final class KeepMacAwake {
    public private(set) var status = KeepAwakeStatus(hold: nil, otherHolderNames: [], preferredDuration: .oneHour) {
        didSet {
            guard status != oldValue else { return }
            for subscriber in subscribers {
                subscriber(status)
            }
        }
    }

    private let preventer: any SleepPreventer
    private let monitor: any PowerAssertionMonitor
    private let scheduler: any DelayScheduler
    private let now: () -> ContinuousClock.Instant
    private var expiry: (any ScheduledAction)?
    private var subscribers: [(KeepAwakeStatus) -> Void] = []

    public init(
        preventer: any SleepPreventer,
        monitor: any PowerAssertionMonitor,
        scheduler: any DelayScheduler,
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.preventer = preventer
        self.monitor = monitor
        self.scheduler = scheduler
        self.now = now
    }

    /// Calls `subscriber` now with the current status and again after every change.
    public func subscribe(_ subscriber: @escaping (KeepAwakeStatus) -> Void) {
        subscribers.append(subscriber)
        subscriber(status)
    }

    /// Keeps the Mac awake for `duration` from now, restarting the timer when it is already on.
    public func turnOn(for duration: KeepAwakeDuration) {
        expiry?.cancel()
        expiry = nil
        guard status.isOn || preventer.preventSleep() else { return }
        let hold = KeepAwakeHold(duration: duration, startedAt: now())
        if let length = duration.length {
            expiry = scheduler.schedule(after: length) { [weak self] in
                self?.turnOff()
            }
        }
        status = KeepAwakeStatus(hold: hold, otherHolderNames: status.otherHolderNames, preferredDuration: duration)
    }

    public func turnOff() {
        expiry?.cancel()
        expiry = nil
        guard status.isOn else { return }
        preventer.allowSleep()
        status = KeepAwakeStatus(
            hold: nil,
            otherHolderNames: status.otherHolderNames,
            preferredDuration: status.preferredDuration
        )
    }

    /// The switch: on with the preferred duration, or off.
    public func toggle() {
        if status.isOn {
            turnOff()
        } else {
            turnOn(for: status.preferredDuration)
        }
    }

    /// Asks macOS again who keeps the Mac awake; called whenever the row is about to show.
    public func refreshOtherHolders() {
        var names: [String] = []
        for record in monitor.assertionsHeldByOtherProcesses() where record.keepsMacAwakeForTheUser {
            if !names.contains(record.holderName) {
                names.append(record.holderName)
            }
        }
        status = KeepAwakeStatus(
            hold: status.hold,
            otherHolderNames: names.sorted(),
            preferredDuration: status.preferredDuration
        )
    }
}
