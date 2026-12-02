#if canImport(AppKit)
import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A screen to draw a synthetic screenshot on, in points with the origin at the top left, at a device's
/// scale: 1179 × 2556 pixels is an iPhone at 3x, 2388 × 1668 an 11-inch iPad at 2x. Text is SF Pro (the
/// system font) through Core Text, cut with "…" the way UIKit cuts a label that doesn't fit.
final class FixtureCanvas {
    enum Align { case left, center, right }

    let pixelWidth: Int
    let pixelHeight: Int
    let scale: CGFloat
    let context: CGContext

    var width: CGFloat { CGFloat(pixelWidth) / scale }
    var height: CGFloat { CGFloat(pixelHeight) / scale }

    init(pixelWidth: Int, pixelHeight: Int, scale: CGFloat, background: CGColor) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.scale = scale
        context = CGContext(
            data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        context.translateBy(x: 0, y: CGFloat(pixelHeight))
        context.scaleBy(x: scale, y: -scale)
        context.setShouldAntialias(true)
        context.setShouldSmoothFonts(false)
        fill(CGRect(x: 0, y: 0, width: width, height: height), background)
    }

    // MARK: - Shapes

    func fill(_ rect: CGRect, _ color: CGColor, radius: CGFloat = 0) {
        context.setFillColor(color)
        if radius > 0 {
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        } else {
            context.fill(rect)
        }
    }

    func circle(center: CGPoint, radius: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    func stroke(from a: CGPoint, to b: CGPoint, _ color: CGColor, width lineWidth: CGFloat) {
        context.setStrokeColor(color)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.move(to: a)
        context.addLine(to: b)
        context.strokePath()
    }

    /// A vertical gradient from `top` to `bottom`, clipped to a rounded rect.
    func gradient(_ rect: CGRect, top: CGColor, bottom: CGColor, radius: CGFloat = 0) {
        context.saveGState()
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, bottom] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
        context.restoreGState()
    }

    /// A made-up cover: a two-colour gradient and a shape, and sometimes a word on it, as real covers have.
    func cover(_ rect: CGRect, seed: Int, radius: CGFloat, word: String? = nil) {
        let palette: [(CGColor, CGColor)] = [
            (.rgb(0xE8_6A_5C), .rgb(0x5B_2A_86)), (.rgb(0x2F_80_ED), .rgb(0x56_CC_F2)), (.rgb(0xF2_C9_4C), .rgb(0xEB_57_57)),
            (.rgb(0x27_AE_60), .rgb(0x1D_3B_2A)), (.rgb(0x9B_51_E0), .rgb(0xF2_99_4A)), (.rgb(0x33_33_33), .rgb(0xBD_BD_BD)),
            (.rgb(0x0F_4C_75), .rgb(0xBB_E1_FA)), (.rgb(0xFF_7E_B3), .rgb(0x3A_1C_71)),
        ]
        let (a, b) = palette[abs(seed) % palette.count]
        gradient(rect, top: a, bottom: b, radius: radius)
        let inset = rect.insetBy(dx: rect.width * 0.28, dy: rect.height * 0.28)
        switch abs(seed / 3) % 3 {
        case 0: circle(center: CGPoint(x: inset.midX, y: inset.midY), radius: inset.width / 2, CGColor.rgb(0xFF_FF_FF, alpha: 0.35))
        case 1: fill(inset, CGColor.rgb(0x00_00_00, alpha: 0.25), radius: 2)
        default: stroke(from: CGPoint(x: rect.minX, y: rect.maxY), to: CGPoint(x: rect.maxX, y: rect.minY), CGColor.rgb(0xFF_FF_FF, alpha: 0.4), width: rect.width * 0.12)
        }
        if let word {
            text(word, x: rect.minX + rect.width * 0.1, top: rect.minY + rect.height * 0.08, size: rect.height * 0.2, weight: .heavy, color: .rgb(0xFF_FF_FF))
        }
    }

    // MARK: - Text

    static func font(_ size: CGFloat, _ weight: NSFont.Weight) -> CTFont {
        NSFont.systemFont(ofSize: size, weight: weight) as CTFont
    }

    static func line(_ string: String, font: CTFont, color: CGColor) -> CTLine {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
    }

    static func width(_ string: String, size: CGFloat, weight: NSFont.Weight) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(line(string, font: font(size, weight), color: .rgb(0)), nil, nil, nil))
    }

    /// Draws `string` with its top at `top` and returns the words that show: all of them, or, when
    /// `maxWidth` is too narrow, the longest start of them that fits with "…" after it (without the "…").
    @discardableResult
    func text(
        _ string: String, x: CGFloat, top: CGFloat, size: CGFloat, weight: NSFont.Weight = .regular, color: CGColor,
        maxWidth: CGFloat? = nil, align: Align = .left
    ) -> String {
        let font = Self.font(size, weight)
        var shown = string
        var drawn = string
        if let maxWidth, Self.width(string, size: size, weight: weight) > maxWidth {
            var characters = Array(string)
            repeat {
                characters.removeLast()
                shown = String(characters).trimmingCharacters(in: .whitespaces)
                drawn = shown + "\u{2026}"
            } while !characters.isEmpty && Self.width(drawn, size: size, weight: weight) > maxWidth
        }
        let line = Self.line(drawn, font: font, color: color)
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let originX: CGFloat = switch align {
        case .left: x
        case .center: x - lineWidth / 2
        case .right: x - lineWidth
        }
        context.saveGState()
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: originX, y: top + CTFontGetAscent(font))
        CTLineDraw(line, context)
        context.restoreGState()
        return shown
    }

    // MARK: - Output

    var image: CGImage { context.makeImage()! }

    /// The canvas as a PNG, eight bits a channel with no alpha, each channel rounded to one of `levels`
    /// values first so the file stays small (a screenshot app's own PNGs are far bigger; the text's edges
    /// keep enough steps for Vision).
    func png(levels: Int = 16) -> Data {
        let rounded = context.makeImage()!
        let width = rounded.width, height = rounded.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let step = 255.0 / Double(levels - 1)
        pixels.withUnsafeMutableBytes { buffer in
            let copy = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )!
            copy.draw(rounded, in: CGRect(x: 0, y: 0, width: width, height: height))
            let bytes = buffer.bindMemory(to: UInt8.self)
            for i in bytes.indices where i % 4 != 3 {
                bytes[i] = UInt8((Double(bytes[i]) / step).rounded() * step)
            }
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let quantized = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, quantized, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }
}

extension CGColor {
    static func rgb(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
        )
    }
}
#endif
