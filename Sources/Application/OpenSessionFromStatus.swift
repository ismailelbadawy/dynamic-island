import Domain

/// Use case: the Claude row on the hovered island opens the session most likely to need the user.
@MainActor
public struct OpenSessionFromStatus {
    private let store: SessionBoardStore
    private let openTerminal: OpenTerminal

    public init(store: SessionBoardStore, openTerminal: OpenTerminal) {
        self.store = store
        self.openTerminal = openTerminal
    }

    public func execute() {
        guard let session = store.board.sessionToOpen else { return }
        openTerminal.execute(session.id)
    }
}
