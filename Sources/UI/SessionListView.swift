import Domain
import SwiftUI

/// The hovered island's glimpse of every Claude Code session: a header with a back button, then one row per
/// session with its source logos and what it is doing. Clicking a row brings that session to the front.
struct SessionListView: View {
    let viewModel: IslandViewModel

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: IslandLayout.sessionListHeaderHeight)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                }
            ForEach(viewModel.sessionListItems) { item in
                SessionListRowView(item: item) {
                    viewModel.openSession(item.id)
                }
                .frame(height: IslandLayout.sessionRowHeight)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, IslandLayout.statusRowsVerticalPadding)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.closeSessionList()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.white.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Back")
            ClaudeLogo(side: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Claude Code")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text(viewModel.sessionListSummary)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.62))
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
    }
}

struct SessionListRowView: View {
    let item: IslandViewModel.SessionListItem
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                ChipView(chip: item.chip, diameter: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.session.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        SessionSourceBadge(source: item.source, side: 13)
                    }
                    Text(item.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(detailColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                activityMark
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.quietGrey)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.session.name), \(item.source.displayName), \(item.detail)")
        .accessibilityHint("Opens this session")
        .accessibilityAddTraits(.isButton)
    }

    private var detailColor: Color {
        item.activity == .waiting ? .white.opacity(0.85) : .white.opacity(0.55)
    }

    @ViewBuilder
    private var activityMark: some View {
        switch item.activity {
        case .waiting:
            statusPill("Waiting", color: .waitingBlue)
        case .done:
            statusPill("Done", color: .doneGreen)
        case .working:
            EmptyView()
        }
    }

    private func statusPill(_ label: String, color: Color) -> some View {
        Text(label)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(color.opacity(0.16)))
            .fixedSize()
    }
}
