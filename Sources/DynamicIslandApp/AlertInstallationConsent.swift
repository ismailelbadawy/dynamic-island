import AppKit
import Domain
import Infrastructure

/// Adapter: asks with a standard alert before the island changes Claude Code's settings.
///
/// The alert is the one moment the island takes focus, because the user must answer it; focus goes back after.
@MainActor
struct AlertInstallationConsent: InstallationConsent {
    func userAgreesToInstallHooks() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Connect DynamicIsland to Claude Code?"
        alert.informativeText = """
            DynamicIsland will add hooks to \(settingsPath) so Claude Code tells the island when a session \
            starts, ends, finishes, or waits for you, and so you can allow or deny tools from the island.

            The hooks only talk to this Mac (127.0.0.1:\(HookEndpoint.defaultPort)). A backup of the file is \
            saved next to it first, and your other settings and hooks stay as they are. You can add or remove the \
            hooks later from the menu bar.
            """
        alert.addButton(withTitle: "Add Hooks")
        alert.addButton(withTitle: "Not Now")
        return run(alert) == .alertFirstButtonReturn
    }

    func userAgreesToRemoveHooks() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Remove DynamicIsland's Claude Code hooks?"
        alert.informativeText = """
            Only DynamicIsland's entries are removed from \(settingsPath). A backup of the file is saved \
            next to it first.
            """
        alert.addButton(withTitle: "Remove Hooks")
        alert.addButton(withTitle: "Cancel")
        return run(alert) == .alertFirstButtonReturn
    }

    func report(_ failure: InstallationFailure) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "DynamicIsland and Claude Code"
        alert.informativeText = failure.message
        alert.addButton(withTitle: "OK")
        run(alert)
    }

    private var settingsPath: String {
        let path = ClaudeSettingsHookInstaller.userSettingsFileURL().path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    @discardableResult
    private func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        NSApp.activate()
        let response = alert.runModal()
        // Hand focus straight back, so the island never keeps it.
        NSApp.deactivate()
        return response
    }
}
