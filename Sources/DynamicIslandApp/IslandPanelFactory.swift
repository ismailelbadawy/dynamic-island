import AppKit
import SwiftUI

/// Builds the borderless, always-on-top panel that hosts the island, centred at the top of the main screen.
///
/// The panel is a fixed transparent canvas, as big as the island's largest state. The island morphs inside it
/// with SwiftUI alone: resizing a window mid-animation is not atomic with SwiftUI's drawing, which made the
/// island jitter and clip.
@MainActor
enum IslandPanelFactory {
    static func makePanel(
        rootView: some View,
        canvasSize: NSSize
    ) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame(for: canvasSize, on: NSScreen.main),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        // Clicks fall through the canvas to the menu bar until the mouse is over the island itself.
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true

        let hostingView = NSHostingView(rootView: rootView)
        // The panel's frame is set explicitly; the SwiftUI content must not size the window.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        return panel
    }

    /// Places the panel around the top centre of its screen (the notch's centre on screens with one).
    static func resize(_ panel: NSPanel, to canvasSize: NSSize) {
        panel.setFrame(frame(for: canvasSize, on: panel.screen ?? NSScreen.main), display: true)
    }

    /// Where an island of this size sits, in screen coordinates.
    static func islandFrame(for size: NSSize, on screen: NSScreen?) -> NSRect {
        frame(for: size, on: screen)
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

/// Reports the mouse entering and leaving the island, and lets clicks through the panel's transparent canvas.
///
/// The panel never becomes key and is mostly empty, so a tracking area cannot tell the island from the
/// canvas around it. Instead every mouse move, in this app or any other, is checked against the island's
/// target frame, the size it is animating towards.
@MainActor
final class IslandMouseTracker {
    /// How far above the screen's top edge the island still counts as hovered, so the very top pixel row
    /// (where the cursor rests when pushed against the edge) is inside it.
    private static let topEdgeAllowance: CGFloat = 4

    private let panel: NSPanel
    private let islandSize: @MainActor () -> CGSize
    private let onHoverChange: @MainActor (Bool) -> Void
    private var isHovering = false
    private var monitors: [Any] = []

    init(
        panel: NSPanel,
        islandSize: @escaping @MainActor () -> CGSize,
        onHoverChange: @escaping @MainActor (Bool) -> Void
    ) {
        self.panel = panel
        self.islandSize = islandSize
        self.onHoverChange = onHoverChange
    }

    func start() {
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(
            matching: events,
            handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        ) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(
            matching: events,
            handler: { [weak self] event in
                MainActor.assumeIsolated { self?.update() }
                return event
            }
        ) {
            monitors.append(local)
        }
        update()
    }

    /// Checks the mouse again, for when the island changes size under a still cursor.
    func update() {
        var frame = IslandPanelFactory.islandFrame(for: islandSize(), on: panel.screen ?? NSScreen.main)
        frame.size.height += Self.topEdgeAllowance
        let isInside = frame.contains(NSEvent.mouseLocation)
        if panel.ignoresMouseEvents == isInside {
            panel.ignoresMouseEvents = !isInside
        }
        guard isInside != isHovering else { return }
        isHovering = isInside
        onHoverChange(isInside)
    }
}
