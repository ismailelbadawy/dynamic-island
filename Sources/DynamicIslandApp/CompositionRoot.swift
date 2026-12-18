import Application
import Infrastructure
import SwiftUI
import UI

/// The only place where concrete adapters are wired to use cases and views.
@MainActor
struct CompositionRoot {
    func makeIslandView() -> some View {
        let loadContent = LoadIslandContent(source: EmptyContentSource())
        return IslandView(viewModel: IslandViewModel(loadContent: loadContent))
    }
}
