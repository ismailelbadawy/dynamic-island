import AppKit
import Domain

/// What the navigator asks macOS to do; a protocol so tests can watch without opening real apps.
@MainActor
public protocol ApplicationOpener {
    /// Opens a folder in the app with this bundle identifier, which brings that folder's window to the front.
    func openFolder(_ path: String, inApplicationWithBundleIdentifier bundleIdentifier: String)
    /// Brings the app with this bundle identifier to the front.
    func activateApplication(withBundleIdentifier bundleIdentifier: String)
}

/// Adapter: brings the app a session runs in to the front.
///
/// - VS Code (extension or integrated terminal): opens the session's folder in VS Code, which focuses the
///   window that already has that folder open.
/// - Terminal.app: activates Terminal. Its scripting interface cannot find a tab by `TERM_SESSION_ID`, so the
///   front Terminal window comes forward rather than the session's own tab.
/// - Anything else: activates the app that launched the CLI, when the hook reported its bundle identifier.
@MainActor
public struct HostTerminalNavigator: TerminalNavigator {
    private let opener: any ApplicationOpener

    public init(opener: any ApplicationOpener = WorkspaceApplicationOpener()) {
        self.opener = opener
    }

    public func showTerminal(for session: Session) {
        switch session.host.application {
        case .visualStudioCodeExtension, .visualStudioCodeTerminal:
            opener.openFolder(
                session.workingDirectory,
                inApplicationWithBundleIdentifier: HostApplication.visualStudioCodeBundleIdentifier
            )
        case .terminal:
            opener.activateApplication(withBundleIdentifier: HostApplication.terminalBundleIdentifier)
        case .other(let bundleIdentifier):
            guard let bundleIdentifier else { return }
            opener.activateApplication(withBundleIdentifier: bundleIdentifier)
        }
    }
}

/// Opens apps through `NSWorkspace`, which works for an agent app that is not itself active.
@MainActor
public struct WorkspaceApplicationOpener: ApplicationOpener {
    public init() {}

    public func openFolder(_ path: String, inApplicationWithBundleIdentifier bundleIdentifier: String) {
        guard !path.isEmpty,
            let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
        else {
            activateApplication(withBundleIdentifier: bundleIdentifier)
            return
        }
        NSWorkspace.shared.open(
            [URL(fileURLWithPath: path, isDirectory: true)],
            withApplicationAt: applicationURL,
            configuration: activatingConfiguration()
        )
    }

    public func activateApplication(withBundleIdentifier bundleIdentifier: String) {
        guard let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
        else { return }
        NSWorkspace.shared.openApplication(at: applicationURL, configuration: activatingConfiguration())
    }

    private func activatingConfiguration() -> NSWorkspace.OpenConfiguration {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        return configuration
    }
}
