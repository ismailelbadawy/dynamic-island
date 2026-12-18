import AppKit
import SwiftUI

/// Builds the borderless, always-on-top panel that hosts the island,
/// centred at the top of the main screen.
@MainActor
enum IslandPanelFactory {
    static let size = NSSize(width: 200, height: 32)

    static func makePanel(rootView: some View) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame(on: NSScreen.main),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: rootView)
        return panel
    }

    private static func frame(on screen: NSScreen?) -> NSRect {
        guard let screenFrame = screen?.frame else { return NSRect(origin: .zero, size: size) }
        return NSRect(
            x: screenFrame.midX - size.width / 2,
            y: screenFrame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }
}
