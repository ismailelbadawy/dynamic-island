import AppKit
import Domain
import SwiftUI

/// Where a session runs, as logos: VS Code and Claude for the Claude Code extension, VS Code and a terminal
/// for the CLI in VS Code's integrated terminal, and a terminal for the CLI in a terminal app.
struct SessionSourceBadge: View {
    let source: SessionSource
    var side: CGFloat = 14

    var body: some View {
        HStack(spacing: side * 0.25) {
            switch source {
            case .visualStudioCodeExtension:
                VisualStudioCodeLogo(side: side)
                ClaudeLogo(side: side)
            case .visualStudioCodeTerminal:
                VisualStudioCodeLogo(side: side)
                TerminalLogo(side: side)
            case .terminal:
                TerminalLogo(side: side)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(source.displayName)
    }
}

/// The icons of the apps installed on this Mac, looked up once. They are the real logos, and nothing
/// is bundled; a drawn stand-in is used when an app is missing.
///
/// Each icon is drawn once into a small bitmap: an `NSImage` holds many representations, and handing one to
/// SwiftUI inside the island's flattened drawing layer rendered the whole layer dimmed.
@MainActor
enum InstalledAppIcons {
    static let visualStudioCode = icon(forBundleIdentifier: HostApplication.visualStudioCodeBundleIdentifier)
    static let claude = icon(forBundleIdentifier: "com.anthropic.claudefordesktop")

    /// Pixels per side: sharp at the badges' sizes on a Retina screen.
    private static let pixelSide = 64

    private static func icon(forBundleIdentifier bundleIdentifier: String) -> CGImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return bitmap(of: NSWorkspace.shared.icon(forFile: url.path))
    }

    private static func bitmap(of image: NSImage) -> CGImage? {
        guard
            let context = CGContext(
                data: nil,
                width: pixelSide,
                height: pixelSide,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .high
        let rect = NSRect(x: 0, y: 0, width: pixelSide, height: pixelSide)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: rect, from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}

struct VisualStudioCodeLogo: View {
    let side: CGFloat

    var body: some View {
        if let icon = InstalledAppIcons.visualStudioCode {
            AppIconImage(icon: icon, side: side)
        } else {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: side * 0.55, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: side, height: side)
                .background(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous).fill(Color.vsCodeBlue))
        }
    }
}

struct ClaudeLogo: View {
    let side: CGFloat
    /// The Claude app's icon when installed; otherwise, or when `drawn`, the spark drawn in Claude's orange.
    var prefersDrawn = false

    var body: some View {
        if !prefersDrawn, let icon = InstalledAppIcons.claude {
            AppIconImage(icon: icon, side: side)
        } else {
            ClaudeSpark()
                .fill(Color.claudeOrange)
                .frame(width: side, height: side)
        }
    }
}

struct TerminalLogo: View {
    let side: CGFloat

    var body: some View {
        Image(systemName: "apple.terminal.fill")
            .font(.system(size: side * 0.82, weight: .medium))
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: side, height: side)
    }
}

/// An app icon drawn a little larger than `side`, because macOS app icons keep a transparent margin around
/// their rounded square.
private struct AppIconImage: View {
    let icon: CGImage
    let side: CGFloat

    var body: some View {
        Image(decorative: icon, scale: 1)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: side * 1.22, height: side * 1.22)
            .frame(width: side, height: side)
    }
}

/// A sunburst of rounded rays, the shape of Claude's mark.
struct ClaudeSpark: Shape {
    private static let rayLengths: [CGFloat] = [1, 0.82, 0.94, 0.78, 1, 0.86, 0.92, 0.8, 0.98, 0.84, 0.9, 0.8]

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let rayWidth = radius * 0.2
        var path = Path()
        for (index, length) in Self.rayLengths.enumerated() {
            let angle = CGFloat(index) / CGFloat(Self.rayLengths.count) * 2 * .pi
            let ray = CGRect(x: -rayWidth / 2, y: radius * 0.12, width: rayWidth, height: radius * length * 0.88)
            let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
            path.addPath(Path(roundedRect: ray, cornerRadius: rayWidth / 2), transform: transform)
        }
        path.addEllipse(
            in: CGRect(
                x: center.x - radius * 0.2,
                y: center.y - radius * 0.2,
                width: radius * 0.4,
                height: radius * 0.4
            )
        )
        return path
    }
}

extension Color {
    static let vsCodeBlue = Color(ChipColor(hex: 0x007ACC))
    static let claudeOrange = Color(ChipColor(hex: 0xD97757))
}
