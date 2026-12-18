import Domain

/// Adapter that supplies no content. Replace with real adapters
/// (system APIs, other apps) once the sprint has chosen what the island shows.
public struct EmptyContentSource: IslandContentSource {
    public init() {}

    public func currentContent() async -> IslandContent? {
        nil
    }
}
