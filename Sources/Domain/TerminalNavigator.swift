/// Port: brings the app that runs a session (a terminal or an editor) to the front, ready for the user's answer.
@MainActor
public protocol TerminalNavigator {
    func showTerminal(for session: Session)
}
