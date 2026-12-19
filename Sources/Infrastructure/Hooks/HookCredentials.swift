import Foundation

/// The secret that every hook call must present, kept in a file only the user can read.
///
/// The file holds a complete `Authorization` header line, so the SessionStart command hook can hand it to
/// `curl -H @file` without the token ever appearing in a command line.
public struct HookCredentials: Equatable, Sendable {
    public static let fileName = "hook-authorization"
    private static let headerPrefix = "Authorization: Bearer "

    public let token: String
    public let fileURL: URL

    public init(token: String, fileURL: URL) {
        self.token = token
        self.fileURL = fileURL
    }

    public var authorizationHeaderValue: String { "Bearer \(token)" }

    /// Reads the token from `directory`, creating the directory and a new random token when there is none.
    public static func loadOrCreate(in directory: URL) throws -> HookCredentials {
        let fileURL = directory.appendingPathComponent(fileName)
        if let existing = try? String(contentsOf: fileURL, encoding: .utf8),
            let token = token(fromHeaderLine: existing)
        {
            try restrictToOwner(fileURL)
            return HookCredentials(token: token, fileURL: fileURL)
        }
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let token = makeToken()
        let contents = Data((headerPrefix + token + "\n").utf8)
        guard
            FileManager.default.createFile(atPath: fileURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: fileURL.path]) }
        try restrictToOwner(fileURL)
        try contents.write(to: fileURL)
        return HookCredentials(token: token, fileURL: fileURL)
    }

    static func token(fromHeaderLine line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(headerPrefix) else { return nil }
        let token = String(trimmed.dropFirst(headerPrefix.count))
        return token.count >= 32 ? token : nil
    }

    /// 32 random bytes as hex; `SystemRandomNumberGenerator` is cryptographically secure on Apple platforms.
    static func makeToken() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<32).map { _ in
            let byte = UInt8.random(in: .min ... .max, using: &generator)
            let hex = String(byte, radix: 16)
            return byte < 0x10 ? "0" + hex : hex
        }
        .joined()
    }

    private static func restrictToOwner(_ fileURL: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
