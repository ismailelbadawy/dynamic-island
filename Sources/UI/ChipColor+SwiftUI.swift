import Domain
import SwiftUI

extension Color {
    init(_ chipColor: ChipColor) {
        self.init(
            .sRGB,
            red: Double(chipColor.red) / 255,
            green: Double(chipColor.green) / 255,
            blue: Double(chipColor.blue) / 255
        )
    }

    /// The blue that marks a session waiting for the user.
    static let waitingBlue = Color(ChipColor(hex: 0x4C9EFF))

    /// The green that marks a session that finished its turn without a question.
    static let doneGreen = Color(ChipColor(hex: 0x34C759))

    /// The calm grey of the quiet state, when no session waits.
    static let quietGrey = Color(ChipColor(hex: 0x8A8A8E))

    /// The cup and pills while the island itself keeps the Mac awake.
    static let keepAwakeYellow = Color(ChipColor(hex: 0xFFD60A))

    /// The cup while only another app keeps the Mac awake.
    static let keepAwakeOrange = Color(ChipColor(hex: 0xFF9F0A))
}

extension ChipColor {
    /// Light chips (such as pale peach) need a dark monogram to stay readable;
    /// mid-tone and dark chips keep a white one.
    public var prefersDarkMonogram: Bool {
        relativeLuminance > 0.4
    }

    /// WCAG relative luminance of the sRGB colour.
    private var relativeLuminance: Double {
        let channels = [red, green, blue].map { Self.linearized(Double($0) / 255) }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    private static func linearized(_ component: Double) -> Double {
        component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
    }
}
