import Domain
import Foundation

/// Adapter: keeps the user's answer to the install offer in `UserDefaults`.
@MainActor
public struct UserDefaultsInstallationPreferences: InstallationPreferences {
    static let declinedKey = "ClaudeCodeHooksInstallationDeclined"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var hasDeclinedInstallation: Bool {
        defaults.bool(forKey: Self.declinedKey)
    }

    public func recordDeclinedInstallation() {
        defaults.set(true, forKey: Self.declinedKey)
    }
}
