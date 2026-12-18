/// Something the island can display.
///
/// Scaffold entity: its shape is decided by the design sprint (see PROJECT.md).
public struct IslandContent: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}
