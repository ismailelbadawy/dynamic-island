import Domain
import Infrastructure
import Testing

@MainActor
private final class SpyApplicationOpener: ApplicationOpener {
    private(set) var openedFolders: [(path: String, bundleIdentifier: String)] = []
    private(set) var activated: [String] = []

    func openFolder(_ path: String, inApplicationWithBundleIdentifier bundleIdentifier: String) {
        openedFolders.append((path, bundleIdentifier))
    }

    func activateApplication(withBundleIdentifier bundleIdentifier: String) {
        activated.append(bundleIdentifier)
    }
}

private func session(host: HostEnvironment) -> Session {
    Session(
        id: SessionID("s"),
        name: "web",
        monogram: "W",
        color: ChipColor(hex: 0),
        workingDirectory: "/Users/me/Dev/my web",
        host: host
    )
}

@MainActor
@Test(arguments: [
    HostEnvironment(claudeCodeEntrypoint: "claude-vscode", visualStudioCodeProcessID: "123"),
    HostEnvironment(termProgram: "vscode", claudeCodeEntrypoint: "cli", bundleIdentifier: "com.microsoft.VSCode"),
])
func visualStudioCodeSessionsOpenTheirFolderInVisualStudioCode(host: HostEnvironment) {
    let opener = SpyApplicationOpener()

    HostTerminalNavigator(opener: opener).showTerminal(for: session(host: host))

    #expect(opener.openedFolders.map(\.path) == ["/Users/me/Dev/my web"])
    #expect(opener.openedFolders.map(\.bundleIdentifier) == ["com.microsoft.VSCode"])
    #expect(opener.activated.isEmpty)
}

@MainActor
@Test func terminalSessionsActivateTerminal() {
    let opener = SpyApplicationOpener()

    HostTerminalNavigator(opener: opener)
        .showTerminal(for: session(host: HostEnvironment(termProgram: "Apple_Terminal", terminalSessionID: "w0t0p0:1")))

    #expect(opener.activated == ["com.apple.Terminal"])
    #expect(opener.openedFolders.isEmpty)
}

@MainActor
@Test func otherHostsActivateTheAppThatLaunchedTheSession() {
    let opener = SpyApplicationOpener()
    let navigator = HostTerminalNavigator(opener: opener)

    navigator.showTerminal(
        for: session(host: HostEnvironment(termProgram: "iTerm.app", bundleIdentifier: "com.googlecode.iterm2"))
    )
    navigator.showTerminal(for: session(host: HostEnvironment()))

    #expect(opener.activated == ["com.googlecode.iterm2"])
}
