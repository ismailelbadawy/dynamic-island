import SwiftUI

public struct IslandView: View {
    @State private var viewModel: IslandViewModel

    public init(viewModel: IslandViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        Capsule()
            .fill(.black)
            .overlay {
                if let content = viewModel.content {
                    Text(content.title)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                }
            }
            .task { await viewModel.refresh() }
    }
}
