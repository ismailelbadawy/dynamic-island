import Infrastructure
import Testing

@Test func emptySourceProvidesNoContent() async {
    #expect(await EmptyContentSource().currentContent() == nil)
}
