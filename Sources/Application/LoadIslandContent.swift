import Domain

/// Use case: load the content the island should show right now.
public struct LoadIslandContent: Sendable {
    private let source: any IslandContentSource

    public init(source: any IslandContentSource) {
        self.source = source
    }

    public func execute() async -> IslandContent? {
        await source.currentContent()
    }
}
