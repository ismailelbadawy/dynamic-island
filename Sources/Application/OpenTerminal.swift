import Domain

/// Use case: jump to the terminal or editor of the session that asked a question.
@MainActor
public struct OpenTerminal {
    private let store: SessionBoardStore
    private let navigator: any TerminalNavigator

    public init(store: SessionBoardStore, navigator: any TerminalNavigator) {
        self.store = store
        self.navigator = navigator
    }

    public func execute(_ sessionID: SessionID) {
        guard let session = store.board.session(withID: sessionID) else { return }
        navigator.showTerminal(for: session)
    }
}
