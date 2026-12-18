import Domain
import Testing

@Test func contentWithSameValuesIsEqual() {
    #expect(IslandContent(id: "a", title: "A") == IslandContent(id: "a", title: "A"))
}
