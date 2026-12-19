import Domain
import Foundation
import Infrastructure
import Testing

private let fixedDate = Date(timeIntervalSince1970: 1_766_150_000)

private struct InstallerScenario {
    let directory: TemporaryDirectory
    let settingsURL: URL
    let credentials: HookCredentials

    init() throws {
        directory = try TemporaryDirectory()
        settingsURL = directory.file("settings.json")
        credentials = HookCredentials(
            token: String(repeating: "ab", count: 32),
            fileURL: directory.file("hook-authorization")
        )
    }

    func installer(port: UInt16 = HookEndpoint.defaultPort, token: String? = nil) -> ClaudeSettingsHookInstaller {
        let credentials = HookCredentials(token: token ?? self.credentials.token, fileURL: self.credentials.fileURL)
        return ClaudeSettingsHookInstaller(
            settingsFileURL: settingsURL,
            definitions: ClaudeHookDefinitions(endpoint: HookEndpoint(port: port), credentials: credentials),
            now: { fixedDate }
        )
    }

    func write(_ text: String) throws {
        try Data(text.utf8).write(to: settingsURL)
    }

    func settingsText() throws -> String {
        try String(contentsOf: settingsURL, encoding: .utf8)
    }

    func settings() throws -> OrderedJSON {
        try OrderedJSON(parsing: Data(contentsOf: settingsURL))
    }

    func backups() throws -> [String] {
        try directory.contents().filter { $0.contains("dynamic-island-backup") }
    }
}

private let userSettings = """
    {
      "model": "opus",
      "permissions": {"allow": ["Bash(npm test)"], "deny": []},
      "hooks": {
        "PreToolUse": [
          {"matcher": "Bash", "hooks": [{"type": "command", "command": "~/bin/check.sh", "timeout": 10}]}
        ],
        "Stop": [
          {"hooks": [{"type": "command", "command": "say done"}]}
        ]
      },
      "cleanupPeriodDays": 30.0
    }
    """

@Test func installIntoAMissingFileCreatesItWithEveryHookAndNoBackup() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    let installer = scenario.installer()
    #expect(try !installer.isInstalled())

    try installer.install()

    #expect(try installer.isInstalled())
    let events = try scenario.settings()["hooks"].map { hooks -> [String] in
        guard case .object(let members) = hooks else { return [] }
        return members.map(\.key)
    }
    #expect(
        events == [
            "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "Notification", "Stop",
        ]
    )
    #expect(try scenario.backups().isEmpty)
}

@Test func installKeepsEverySettingAndHookAndBacksTheFileUpFirst() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(userSettings)

    try scenario.installer().install()

    let settings = try scenario.settings()
    #expect(settings["model"] == .string("opus"))
    #expect(settings["permissions"] == (try OrderedJSON(parsing: Data(userSettings.utf8)))["permissions"])
    #expect(settings["cleanupPeriodDays"] == .number("30.0"))
    let preToolUse = try #require(settings["hooks"]?["PreToolUse"]?.arrayValue)
    #expect(preToolUse.count == 2)
    #expect(preToolUse[0]["matcher"] == .string("Bash"))
    #expect(settings["hooks"]?["Stop"]?.arrayValue?.count == 2)

    let backups = try scenario.backups()
    #expect(backups.count == 1)
    let backupText = try String(contentsOf: scenario.directory.file(try #require(backups.first)), encoding: .utf8)
    #expect(backupText == userSettings)
}

@Test func installingAgainReplacesOldIslandEntriesInsteadOfAddingMore() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(userSettings)
    try scenario.installer(port: 40_000, token: String(repeating: "cd", count: 32)).install()
    let current = scenario.installer()
    #expect(try !current.isInstalled())

    try current.install()

    #expect(try current.isInstalled())
    let settings = try scenario.settings()
    #expect(settings["hooks"]?["PreToolUse"]?.arrayValue?.count == 2)
    #expect(settings["hooks"]?["SessionStart"]?.arrayValue?.count == 1)
    #expect(!(try scenario.settingsText()).contains("40000"))
}

@Test func uninstallRemovesOnlyIslandEntries() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(userSettings)
    let installer = scenario.installer()
    try installer.install()

    try installer.uninstall()

    #expect(try scenario.settings() == (try OrderedJSON(parsing: Data(userSettings.utf8))))
    #expect(try !installer.isInstalled())
    #expect(try scenario.backups().count == 2)
}

@Test func uninstallLeavesAFileWithoutIslandHooksUntouched() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(userSettings)

    try scenario.installer().uninstall()

    #expect(try scenario.settingsText() == userSettings)
    #expect(try scenario.backups().isEmpty)
}

@Test func uninstallDropsTheHooksKeyWhenOnlyIslandHooksWereThere() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(#"{"model": "opus"}"#)
    try scenario.installer().install()

    try scenario.installer().uninstall()

    #expect(try scenario.settings() == .object([.init("model", .string("opus"))]))
}

@Test func invalidSettingsAreNeverOverwritten() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(#"{"model": "opus",}"#)

    #expect(throws: InstallationFailure.self) {
        try scenario.installer().install()
    }
    #expect(try scenario.settingsText() == #"{"model": "opus",}"#)
    #expect(try scenario.backups().isEmpty)
}

@Test func settingsThatAreNotAnObjectAreRejected() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write("[]")

    #expect(throws: InstallationFailure.self) {
        try scenario.installer().install()
    }
}

@Test func symlinkedSettingsStayASymlinkAndKeepTheirPermissions() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    let realFile = scenario.directory.file("dotfiles-settings.json")
    try Data(userSettings.utf8).write(to: realFile)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: realFile.path)
    try FileManager.default.createSymbolicLink(at: scenario.settingsURL, withDestinationURL: realFile)

    try scenario.installer().install()

    let attributes = try FileManager.default.attributesOfItem(atPath: scenario.settingsURL.path)
    #expect(attributes[.type] as? FileAttributeType == .typeSymbolicLink)
    #expect(try scenario.installer().isInstalled())
    let realAttributes = try FileManager.default.attributesOfItem(atPath: realFile.path)
    #expect((realAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
}

@Test func backupsTakenInTheSameSecondDoNotOverwriteEachOther() throws {
    let scenario = try InstallerScenario()
    defer { scenario.directory.remove() }
    try scenario.write(userSettings)
    let installer = scenario.installer()

    try installer.install()
    try installer.uninstall()
    try installer.install()

    #expect(try scenario.backups().count == 3)
}

@Test func settingsFileFollowsClaudeConfigDirectory() {
    let home = URL(fileURLWithPath: "/Users/me")

    #expect(
        ClaudeSettingsHookInstaller.userSettingsFileURL(environment: [:], homeDirectory: home).path
            == "/Users/me/.claude/settings.json"
    )
    #expect(
        ClaudeSettingsHookInstaller.userSettingsFileURL(
            environment: ["CLAUDE_CONFIG_DIR": "/tmp/claude config"],
            homeDirectory: home
        ).path == "/tmp/claude config/settings.json"
    )
}
