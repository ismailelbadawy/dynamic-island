import Domain
import Foundation

/// Adapter: merges the island's hooks into a Claude Code settings file, and takes them out again.
///
/// Every change first copies the file to a timestamped backup next to it. Only island entries are added or
/// removed; every other setting and hook keeps its place, order and spelling.
public struct ClaudeSettingsHookInstaller: HookInstaller {
    private let settingsFileURL: URL
    private let definitions: ClaudeHookDefinitions
    private let now: @Sendable () -> Date

    public init(
        settingsFileURL: URL,
        definitions: ClaudeHookDefinitions,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.settingsFileURL = settingsFileURL
        self.definitions = definitions
        self.now = now
    }

    /// `$CLAUDE_CONFIG_DIR/settings.json` when that variable is set, as Claude Code does, else `~/.claude/settings.json`.
    public static func userSettingsFileURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let directory =
            environment["CLAUDE_CONFIG_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? homeDirectory.appendingPathComponent(".claude")
        return directory.appendingPathComponent("settings.json")
    }

    public func isInstalled() throws -> Bool {
        guard let settings = try readSettings() else { return false }
        return definitions.groups.allSatisfy { event, group in
            settings["hooks"]?[event]?.arrayValue?.contains(group) == true
        }
    }

    public func install() throws {
        var settings = try readSettings() ?? .object([])
        guard case .object = settings else { throw failure("The settings file does not contain a JSON object.") }
        try backUp()
        settings = Self.removingIslandHooks(from: settings)
        var hooks = settings["hooks"] ?? .object([])
        guard case .object = hooks else { throw failure("The \"hooks\" setting is not a JSON object.") }
        for (event, group) in definitions.groups {
            var groups = hooks[event]?.arrayValue ?? []
            groups.append(group)
            hooks.setMember(event, to: .array(groups))
        }
        settings.setMember("hooks", to: hooks)
        try write(settings)
    }

    public func uninstall() throws {
        guard let settings = try readSettings() else { return }
        let cleaned = Self.removingIslandHooks(from: settings)
        guard cleaned != settings else { return }
        try backUp()
        try write(cleaned)
    }

    /// Removes every island handler; matcher groups and events left empty by that go too.
    static func removingIslandHooks(from settings: OrderedJSON) -> OrderedJSON {
        guard case .object(let events) = settings["hooks"] else { return settings }
        var keptEvents: [OrderedJSON.Member] = []
        for event in events {
            guard case .array(let groups) = event.value else {
                keptEvents.append(event)
                continue
            }
            let keptGroups = groups.compactMap(removingIslandHandlers(from:))
            if !keptGroups.isEmpty || groups.isEmpty {
                keptEvents.append(.init(event.key, .array(keptGroups)))
            }
        }
        var result = settings
        result.setMember("hooks", to: keptEvents.isEmpty ? nil : .object(keptEvents))
        return result
    }

    /// The group without island handlers, or `nil` when nothing else was in it.
    private static func removingIslandHandlers(from group: OrderedJSON) -> OrderedJSON? {
        guard let handlers = group["hooks"]?.arrayValue else { return group }
        let kept = handlers.filter { !ClaudeHookDefinitions.isIslandHandler($0) }
        guard kept.count != handlers.count else { return group }
        guard !kept.isEmpty else { return nil }
        var result = group
        result.setMember("hooks", to: .array(kept))
        return result
    }

    // MARK: - Files

    /// The real file behind the settings path, so a symlinked settings file (dotfiles) stays a symlink.
    private var resolvedFileURL: URL {
        settingsFileURL.resolvingSymlinksInPath()
    }

    private func readSettings() throws -> OrderedJSON? {
        guard FileManager.default.fileExists(atPath: resolvedFileURL.path) else { return nil }
        let data = try Data(contentsOf: resolvedFileURL)
        guard !data.allSatisfy({ [0x20, 0x0A, 0x0D, 0x09].contains($0) }) else { return .object([]) }
        do {
            return try OrderedJSON(parsing: data)
        } catch {
            throw failure("\(settingsFileURL.path) is not valid JSON (\(error)). Nothing was changed.")
        }
    }

    private func backUp() throws {
        let source = resolvedFileURL
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let baseName = "\(settingsFileURL.lastPathComponent).dynamic-island-backup-\(formatter.string(from: now()))"
        let directory = settingsFileURL.deletingLastPathComponent()
        var backupURL = directory.appendingPathComponent(baseName)
        var attempt = 1
        while FileManager.default.fileExists(atPath: backupURL.path) {
            attempt += 1
            backupURL = directory.appendingPathComponent("\(baseName)-\(attempt)")
        }
        try FileManager.default.copyItem(at: source, to: backupURL)
    }

    private func write(_ settings: OrderedJSON) throws {
        let target = resolvedFileURL
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let permissions = try? FileManager.default.attributesOfItem(atPath: target.path)[.posixPermissions]
        try settings.serialized().write(to: target, options: .atomic)
        if let permissions {
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
        }
    }

    private func failure(_ message: String) -> InstallationFailure {
        InstallationFailure(message: message)
    }
}
