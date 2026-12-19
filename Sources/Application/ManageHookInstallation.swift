import Domain

/// Use case: offer to add the island's hooks to Claude Code at launch, and take them out on request.
@MainActor
public struct ManageHookInstallation {
    private let installer: any HookInstaller
    private let consent: any InstallationConsent

    public init(installer: any HookInstaller, consent: any InstallationConsent) {
        self.installer = installer
        self.consent = consent
    }

    /// Asks first, and changes the settings only when the user agrees.
    @discardableResult
    public func offerInstallation() -> Bool {
        perform {
            guard try !installer.isInstalled(), consent.userAgreesToInstallHooks() else { return false }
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
