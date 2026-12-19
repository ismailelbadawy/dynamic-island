import SwiftUI

/// The island's timing, in one place so the shape and its content move as one.
enum IslandMotion {
    /// Growing into a banner, ticket or the status rows: a quick spring with a little overshoot.
    static let expand = Animation.spring(duration: 0.42, bounce: 0.2)
    /// Shrinking back beside the notch: critically damped, so it never dips below its resting size.
    static let collapse = Animation.spring(duration: 0.36, bounce: 0)
    /// The leaving state is gone before the arriving one shows, so the two are never readable together.
    static let contentOut = Animation.easeOut(duration: 0.12)
    /// The arriving state starts as the leaving one finishes, while the shape is still moving towards it.
    static let contentIn = Animation.spring(duration: 0.34, bounce: 0).delay(0.1)
}

/// How a state's content arrives on and leaves the island: it fades, blurs and settles from slightly smaller,
/// anchored to the top edge the island hangs from.
struct IslandContentTransition: Transition {
    /// Where arriving content starts.
    static let hidden = IslandContentTransition(scale: 0.94, blurRadius: 6)
    /// Where leaving content ends: a shorter way, since it is gone sooner.
    static let leaving = IslandContentTransition(scale: 0.97, blurRadius: 4)

    let scale: CGFloat
    let blurRadius: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(IslandContentLook(transition: self, isShown: phase.isIdentity))
    }
}

/// Shows or hides content that stays in the view tree, with the same look as `IslandContentTransition`.
struct IslandContentVisibility: ViewModifier {
    /// Hidden layers are fully transparent, so they cost nothing to draw.
    static let hiddenOpacity = 0.0

    let isVisible: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .modifier(
                IslandContentLook(
                    transition: isVisible ? .hidden : .leaving,
                    isShown: isVisible,
                    hiddenOpacity: Self.hiddenOpacity
                )
            )
            .animation(
                reduceMotion ? nil : (isVisible ? IslandMotion.contentIn : IslandMotion.contentOut),
                value: isVisible
            )
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .environment(\.isIslandContentVisible, isVisible)
    }
}

private struct IslandContentLook: ViewModifier {
    let transition: IslandContentTransition
    let isShown: Bool
    var hiddenOpacity: Double = 0

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : hiddenOpacity)
            .scaleEffect(isShown ? 1 : transition.scale, anchor: .top)
            .blur(radius: isShown ? 0 : transition.blurRadius)
    }
}

extension EnvironmentValues {
    /// False inside island content that is laid out but hidden, so it can pause its own animations and timers.
    @Entry var isIslandContentVisible = true
}
