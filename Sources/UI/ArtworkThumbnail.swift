import CoreGraphics
import Domain
import Foundation
import ImageIO

/// Turns a track's artwork into a small bitmap that is already decoded, so drawing the media row never
/// decodes a full-size image on the first frame of the island's expand animation.
enum ArtworkThumbnail {
    /// The media row's 48 pt tile at up to 3× scale.
    static let maximumPixelSize = 144

    static func make(from artwork: Artwork) -> CGImage? {
        let data = Data(artwork.imageData)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The artwork's average colour, lifted so it reads on the black island. It tints the waveform, as on
    /// the iPhone.
    static func accentColor(of image: CGImage) -> ArtworkAccent? {
        var pixel: [UInt8] = [0, 0, 0, 0]
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress,
                    width: 1,
                    height: 1,
                    bitsPerComponent: 8,
                    bytesPerRow: 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        return ArtworkAccent(redByte: pixel[0], greenByte: pixel[1], blueByte: pixel[2]).liftedForDarkBackground()
    }
}

/// A colour taken from artwork, in sRGB components from 0 to 1.
public struct ArtworkAccent: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(redByte red: UInt8, greenByte green: UInt8, blueByte blue: UInt8) {
        self.init(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    /// Raises the brightest channel to at least `minimumBrightness`, keeping the hue, so dark covers still
    /// give a colour that reads on black. Near-black covers give a light grey.
    func liftedForDarkBackground(minimumBrightness: Double = 0.75) -> ArtworkAccent {
        let brightest = max(red, green, blue)
        guard brightest < minimumBrightness else { return self }
        guard brightest > 0.02 else {
            return ArtworkAccent(red: minimumBrightness, green: minimumBrightness, blue: minimumBrightness)
        }
        let gain = minimumBrightness / brightest
        return ArtworkAccent(red: red * gain, green: green * gain, blue: blue * gain)
    }
}
