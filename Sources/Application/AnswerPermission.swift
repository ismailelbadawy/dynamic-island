import Domain

/// Use case: the user allows or denies a tool right on the island.
@MainActor
public struct AnswerPermission {
    private let store: SessionBoardStore
    private let pendingPermissions: PendingPermissions

    public init(store: SessionBoardStore, pendingPermissions: PendingPermissions) {
        self.store = store
        self.pendingPermissions = pendingPermissions
    }

    /// Returns `false` and changes nothing when Claude Code no longer waits for this answer.
    @discardableResult
    public func execute(_ questionID: QuestionID, decision: PermissionDecision) -> Bool {
        guard store.board.question(withID: questionID)?.isAnswerableOnIsland == true,
            pendingPermissions.waitingQuestionIDs.contains(questionID)
        else { return false }
        store.update { $0.resolve(questionID) }
        pendingPermissions.resolve(questionID, with: decision)
        return true
    }
}
