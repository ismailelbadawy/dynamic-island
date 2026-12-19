import Domain

/// Holds the one shared `SessionBoard` and tells subscribers whenever it changes.
@MainActor
public final class SessionBoardStore {
    public private(set) var board = SessionBoard()
    private var subscribers: [(SessionBoard) -> Void] = []

    public init() {}

    /// Calls `subscriber` now with the current board and again after every change.
    public func subscribe(_ subscriber: @escaping (SessionBoard) -> Void) {
        subscribers.append(subscriber)
        subscriber(board)
    }

    public func update(_ change: (inout SessionBoard) -> Void) {
        var updated = board
        change(&updated)
        guard updated != board else { return }
        board = updated
        notifySubscribers()
    }

    public func reset() {
        update { $0 = SessionBoard() }
    }

    private func notifySubscribers() {
        for subscriber in subscribers {
            subscriber(board)
        }
    }
}
