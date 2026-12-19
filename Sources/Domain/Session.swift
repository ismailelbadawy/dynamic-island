/// Identifies one Claude Code session.
public struct SessionID: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

/// An opaque sRGB colour that identifies a session at a glance.
public struct ChipColor: Equatable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Creates a colour from a 24-bit `0xRRGGBB` value.
    public init(hex: UInt32) {
        self.init(
            red: UInt8(truncatingIfNeeded: hex >> 16),
            green: UInt8(truncatingIfNeeded: hex >> 8),
            blue: UInt8(truncatingIfNeeded: hex)
        )
    }
}

/// A running Claude Code session in one project folder.
public struct Session: Equatable, Sendable, Identifiable {
    public let id: SessionID
    /// The project folder's name, shown on the island.
    public let name: String
    public let monogram: String
    public let color: ChipColor
    /// The full path of the project folder.
    public let workingDirectory: String
    public let host: HostEnvironment

    public init(
        id: SessionID,
        name: String,
        monogram: String,
        color: ChipColor,
        workingDirectory: String,
        host: HostEnvironment
    ) {
        self.id = id
        self.name = name
        self.monogram = monogram
        self.color = color
        self.workingDirectory = workingDirectory
        self.host = host
    }
}
