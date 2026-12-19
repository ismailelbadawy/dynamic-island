import Domain

/// Builds the island's picture of a session from the folder it runs in.
public struct SessionFactory: Sendable {
    /// Chip colours, picked from the session ID so a session keeps its colour for its whole life.
    public static let palette: [ChipColor] = [
        ChipColor(hex: 0xF6C7A8),
        ChipColor(hex: 0x8F86E8),
        ChipColor(hex: 0x6F6B66),
        ChipColor(hex: 0x5FB3A1),
        ChipColor(hex: 0xE07A8B),
        ChipColor(hex: 0xD9B44A),
        ChipColor(hex: 0x6C9BD2),
    ]

    public init() {}

    public func makeSession(id: SessionID, workingDirectory: String, host: HostEnvironment) -> Session {
        let name = Self.folderName(of: workingDirectory)
        return Session(
            id: id,
            name: name,
            monogram: Self.monogram(for: name),
            color: Self.color(for: id),
            workingDirectory: workingDirectory,
            host: host
        )
    }

    /// The last component of a path, such as "web" for "/Users/me/Dev/web/".
    public static func folderName(of path: String) -> String {
        let components = path.split(separator: "/", omittingEmptySubsequences: true)
        guard let last = components.last else { return path.isEmpty ? "session" : "/" }
        return String(last)
    }

    /// The first letter or digit of the name, upper-cased.
    public static func monogram(for name: String) -> String {
        guard let first = name.first(where: { $0.isLetter || $0.isNumber }) else { return "?" }
        return first.uppercased()
    }

    /// A stable pick from the palette: Swift's `hashValue` changes between launches, so this sums the bytes.
    static func color(for sessionID: SessionID) -> ChipColor {
        let sum = sessionID.rawValue.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0x7FFF_FFFF }
        return palette[sum % palette.count]
    }
}
