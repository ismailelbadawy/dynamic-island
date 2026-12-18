import Application
import Domain
import Testing
import UI

private struct StubSource: IslandContentSource {
    let content: IslandContent?
    func currentContent() async -> IslandContent? { content }
}

@MainActor
@Test func refreshPublishesLoadedContent() async {
    let expected = IslandContent(id: "1", title: "Hello")
    let viewModel = IslandViewModel(loadContent: LoadIslandContent(source: StubSource(content: expected)))

    await viewModel.refresh()

    #expect(viewModel.content == expected)
}
