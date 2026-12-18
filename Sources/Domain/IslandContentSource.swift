/// Port: anything that can supply content to the island.
///
/// Implemented by adapters in the Infrastructure module.
public protocol IslandContentSource: Sendable {
    func currentContent() async -> IslandContent?
}
