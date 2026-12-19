/// Port: adds the island's hooks to Claude Code's user settings, or takes them out again.
public protocol HookInstaller: Sendable {
    /// True when every island hook is in the settings, with the current address and token.
    func isInstalled() throws -> Bool
    /// Backs the settings file up, then merges the island's hooks into it without touching anything else.
    func install() throws
    /// Backs the settings file up, then removes only the island's hooks.
    func uninstall() throws
}

/// Port: asks the user whether the island may change Claude Code's settings.
@MainActor
public protocol InstallationConsent {
    func userAgreesToInstallHooks() -> Bool
    func userAgreesToRemoveHooks() -> Bool
    func report(_ failure: InstallationFailure)
}

/// Why installing or removing the hooks did not work.
public struct InstallationFailure: Error, Equatable, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

/// Port: remembers the user's answer to the install offer, so declining it once is enough.
@MainActor
public protocol InstallationPreferences {
    var hasDeclinedInstallation: Bool { get }
    func recordDeclinedInstallation()
}
