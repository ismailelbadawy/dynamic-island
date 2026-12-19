import Domain
import Testing

@Test func terminalAppIsRecognisedFromTermProgram() {
    let host = HostEnvironment(
        termProgram: "Apple_Terminal",
        claudeCodeEntrypoint: "cli",
        terminalSessionID: "w0t0p0:ABC"
    )

    #expect(host.application == .terminal)
}

@Test func cliInVisualStudioCodesTerminalIsRecognised() {
    let host = HostEnvironment(
        termProgram: "vscode",
        claudeCodeEntrypoint: "cli",
        bundleIdentifier: "com.microsoft.VSCode"
    )

    #expect(host.application == .visualStudioCodeTerminal)
}

@Test func visualStudioCodeExtensionIsRecognisedFromEntrypointOrProcessID() {
    #expect(HostEnvironment(claudeCodeEntrypoint: "claude-vscode").application == .visualStudioCodeExtension)
    #expect(HostEnvironment(visualStudioCodeProcessID: "4242").application == .visualStudioCodeExtension)
}

@Test func otherHostsKeepTheLaunchingAppsBundleIdentifier() {
    let host = HostEnvironment(termProgram: "iTerm.app", bundleIdentifier: "com.googlecode.iterm2")

    #expect(host.application == .other(bundleIdentifier: "com.googlecode.iterm2"))
}

@Test func sessionsAreLabelledByWhereTheyRun() {
    #expect(HostEnvironment(claudeCodeEntrypoint: "claude-vscode").application.source == .visualStudioCodeExtension)
    #expect(HostEnvironment(termProgram: "vscode").application.source == .visualStudioCodeTerminal)
    #expect(HostEnvironment(termProgram: "Apple_Terminal").application.source == .terminal)
    #expect(
        HostEnvironment(termProgram: "iTerm.app", bundleIdentifier: "com.googlecode.iterm2").application.source
            == .terminal
    )
    #expect(HostEnvironment().application.source == .terminal)
}

@Test func emptyValuesCountAsMissing() {
    let host = HostEnvironment(
        termProgram: "",
        claudeCodeEntrypoint: "",
        visualStudioCodeProcessID: "",
        bundleIdentifier: ""
    )

    #expect(host.visualStudioCodeProcessID == nil)
    #expect(host.application == .other(bundleIdentifier: nil))
}

@Test func onlyPermissionPromptsMeanTheSessionWaits() {
    #expect(NotificationType(rawValue: "permission_prompt").meansWaitingForUser)
    #expect(NotificationType(rawValue: "idle_prompt") == .idlePrompt)
    #expect(!NotificationType(rawValue: "idle_prompt").meansWaitingForUser)
    #expect(!NotificationType(rawValue: "auth_success").meansWaitingForUser)
}
