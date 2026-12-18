import Application
import Domain
import Observation

@MainActor
@Observable
public final class IslandViewModel {
    public private(set) var content: IslandContent?

    private let loadContent: LoadIslandContent

    public init(loadContent: LoadIslandContent) {
        self.loadContent = loadContent
    }

    public func refresh() async {
        content = await loadContent.execute()
    }
}
