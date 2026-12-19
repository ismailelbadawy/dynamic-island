import AppKit
import SwiftUI

/// Builds the borderless, always-on-top panel that hosts the island,
/// centred at the top of the main screen, and keeps it centred as it resizes.
@MainActor
enum IslandPanelFactory {
    static func makePanel(
        rootView: some View,
        size: NSSize,
        onHoverChange: @escaping @MainActor (Bool) -> Void
    ) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame(for: size, on: NSScreen.main),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

        let hostingView = NSHostingView(rootView: rootView)
        // The panel's frame is set explicitly; the SwiftUI content must not size the window.
        hostingView.sizingOptions = []
        panel.contentView = HoverTrackingView(content: hostingView, onHoverChange: onHoverChange)
        return panel
    }

    /// Resizes the panel around the top centre of its screen (the notch's centre on screens with one).
    static func resize(_ panel: NSPanel, to size: NSSize) {
        panel.setFrame(frame(for: size, on: panel.screen ?? NSScreen.main), display: true)
    }

    /// The size of the screen's camera notch, or `nil` when the screen has none.
    static func notchSize(of screen: NSScreen?) -> NSSize? {
        notchFrame(of: screen)?.size
    }

    private static func notchFrame(of screen: NSScreen?) -> NSRect? {
        guard let screen, screen.safeAreaInsets.top > 0,
            let leftOfNotch = screen.auxiliaryTopLeftArea,
            let rightOfNotch = screen.auxiliaryTopRightArea,
            rightOfNotch.minX > leftOfNotch.maxX
        else { return nil }
        let height = screen.safeAreaInsets.top
        return NSRect(
            x: leftOfNotch.maxX,
            y: screen.frame.maxY - height,
            width: rightOfNotch.minX - leftOfNotch.maxX,
            height: height
        )
    }

    private static func frame(for size: NSSize, on screen: NSScreen?) -> NSRect {
        guard let screen else { return NSRect(origin: .zero, size: size) }
        let centreX = notchFrame(of: screen)?.midX ?? screen.frame.midX
        return NSRect(
            x: centreX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }
}

/// Reports the mouse entering and leaving the island, even though the panel never becomes key.
final class HoverTrackingView: NSView {
    private let onHoverChange: @MainActor (Bool) -> Void

    init(content: NSView, onHoverChange: @escaping @MainActor (Bool) -> Void) {
        self.onHoverChange = onHoverChange
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        addTrackingArea(
            NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChange(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChange(false)
    }
}
