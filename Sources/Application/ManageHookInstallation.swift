import Domain

/// Use case: offer the island's hooks to Claude Code once at launch, and install or remove them from the menu.
@MainActor
public struct ManageHookInstallation {
    private let installer: any HookInstaller
    private let consent: any InstallationConsent
    private let preferences: any InstallationPreferences

    public init(
        installer: any HookInstaller,
        consent: any InstallationConsent,
        preferences: any InstallationPreferences
    ) {
        self.installer = installer
        self.consent = consent
        self.preferences = preferences
    }

    /// True when the hooks are in the settings; an unreadable settings file counts as not installed.
    public var hooksAreInstalled: Bool {
        (try? installer.isInstalled()) ?? false
    }

    /// Asks at launch unless the hooks are installed or the user declined before; a "no" is remembered.
    @discardableResult
    public func offerInstallationAtLaunch() -> Bool {
        perform {
            guard !preferences.hasDeclinedInstallation, try !installer.isInstalled() else { return false }
            guard consent.userAgreesToInstallHooks() else {
                preferences.recordDeclinedInstallation()
                return false
            }
            try installer.install()
            return true
        }
    }

    /// The menu's install item: always asks, whatever the user answered at launch.
    @discardableResult
    public func installOnRequest() -> Bool {
        perform {
            guard consent.userAgreesToInstallHooks() else { return false }
            try installer.install()
            return true
        }
    }

    @discardableResult
    public func removeInstallation() -> Bool {
        perform {
            guard consent.userAgreesToRemoveHooks() else { return false }
            try installer.uninstall()
            return true
        }
    }

    private func perform(_ work: () throws -> Bool) -> Bool {
        do {
            return try work()
        } catch let failure as InstallationFailure {
            consent.report(failure)
        } catch {
            consent.report(InstallationFailure(message: "\(error)"))
        }
        return false
    }
}
