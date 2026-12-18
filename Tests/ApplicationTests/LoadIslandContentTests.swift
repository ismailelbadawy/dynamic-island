import Application
import Domain
import Testing

private struct StubSource: IslandContentSource {
    let content: IslandContent?
    func currentContent() async -> IslandContent? { content }
}

@Test func returnsContentFromSource() async {
    let expected = IslandContent(id: "1", title: "Hello")
    let useCase = LoadIslandContent(source: StubSource(content: expected))

    #expect(await useCase.execute() == expected)
}

@Test func returnsNilWhenSourceIsEmpty() async {
    let useCase = LoadIslandContent(source: StubSource(content: nil))

    #expect(await useCase.execute() == nil)
}
