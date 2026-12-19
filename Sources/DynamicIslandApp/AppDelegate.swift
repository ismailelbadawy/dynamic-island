import AppKit
import Sparkle
import UI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let composition = CompositionRoot()
    private var islandPanel: NSPanel?
    private var mouseTracker: IslandMouseTracker?
    private var statusItem: NSStatusItem?
    private var installHooksItem: NSMenuItem?
    private var removeHooksItem: NSMenuItem?
    private lazy var updaterController = SPUStandardUpdaterController(
        startingUpdater: Bundle.main.bundleIdentifier != nil,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Launching through Finder or `open` activates the app; hand focus straight back so the
        // tester's typing keeps going to the app they were using.
        if NSApp.isActive {
            NSApp.deactivate()
        }
        let islandViewModel = composition.islandViewModel
        islandViewModel.updateNotchSize(IslandPanelFactory.notchSize(of: NSScreen.main))
        let panel = IslandPanelFactory.makePanel(
            rootView: composition.makeIslandView(),
            canvasSize: islandViewModel.layout.canvasSize
        )
        panel.orderFrontRegardless()
        islandPanel = panel
        let tracker = IslandMouseTracker(
            panel: panel,
            islandSize: { islandViewModel.panelSize },
            onHoverChange: { islandViewModel.hoverChanged($0) }
        )
        mouseTracker = tracker
        // The island animates inside the fixed panel; only whether the cursor is over it can change.
        islandViewModel.onPanelSizeChange = { _ in tracker.update() }
        tracker.start()
        statusItem = makeStatusItem()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        composition.start()
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        guard let panel = islandPanel else { return }
        let islandViewModel = composition.islandViewModel
        islandViewModel.updateNotchSize(IslandPanelFactory.notchSize(of: panel.screen ?? NSScreen.main))
        IslandPanelFactory.resize(panel, to: islandViewModel.layout.canvasSize)
        mouseTracker?.update()
    }

    @objc private func installHooks(_ sender: Any?) {
        composition.installHooks()
    }

    @objc private func removeHooks(_ sender: Any?) {
        composition.removeHooks()
    }

    /// Shows "Install" only while the hooks are missing and "Remove" only while they are there.
    func menuNeedsUpdate(_ menu: NSMenu) {
        let isInstalled = composition.hooksAreInstalled
        installHooksItem?.isHidden = isInstalled
        removeHooksItem?.isHidden = !isInstalled
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "DynamicIsland")

        let menu = NSMenu()
        menu.delegate = self
        let installHooks = NSMenuItem(
            title: "Install Claude Code Hooks…",
            action: #selector(installHooks(_:)),
            keyEquivalent: ""
        )
        installHooks.target = self
        menu.addItem(installHooks)
        installHooksItem = installHooks
        let removeHooks = NSMenuItem(
            title: "Remove Claude Code Hooks…",
            action: #selector(removeHooks(_:)),
            keyEquivalent: ""
        )
        removeHooks.target = self
        menu.addItem(removeHooks)
        removeHooksItem = removeHooks
        menu.addItem(.separator())
        let updates = NSMenuItem(
            title: "Check for Updates…",
            action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)),
            keyEquivalent: ""
        )
        updates.target = updaterController
        menu.addItem(updates)
        menu.addItem(.separator())
        menu.addItem(
            NSMenuItem(title: "Quit DynamicIsland", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        )
        item.menu = menu
        return item
    }
}
