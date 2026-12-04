// The App Store's Search Results art for 1.1.1 (marketing's plan, 2026-12-03): 3:2 at 3840x2560, with everything
// that matters inside the 2168x1030 safe area in its middle. The caption on the left in Starhop Semibold, and on the
// right the Song page as the app draws it: its key and BPM, then Try Next's first rows and their reasons, two real
// slices of one demo song's page (a Pro Max shot, 3x) stacked into one panel. Mixes Into and Comes From, which sit
// between them on the page, are left out so the slices fit the safe area's height. The night and its key-coloured
// stars are the store frames' (compose.swift). Demo library only, no prices, no "(Pro)".
//
//   swiftc -O -o build/storeshots/bin/search-art Tools/storeshots/search-art.swift
//   build/storeshots/bin/search-art <raw.png> <out.png> <stats y0> <stats y1> <try next y0> <try next y1>
//       (the slices' rows in the raw's pixels; each runs the raw's full width)
//   CAPTION="Will these two mix?|Here's why" (lines split by "|"; that's the default)
//
// Run it from the checkout's root: the face is Tools/promo/face/fonts/Starhop-Semibold.otf.
import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
guard a.count == 7, let y0 = Int(a[3]), let y1 = Int(a[4]), let t0 = Int(a[5]), let t1 = Int(a[6]) else {
    fatalError("usage: search-art <raw.png> <out.png> <stats y0> <stats y1> <try next y0> <try next y1>")
}
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil),
      let raw = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("no raw at \(a[1])") }
let W = 3840, H = 2560
let safe = CGRect(x: (W - 2168) / 2, y: (H - 1030) / 2, width: 2168, height: 1030)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(H)); ctx.scaleBy(x: 1, y: -1)       // top-left origin
ctx.interpolationQuality = .high

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}
let night = rgb(0x060911), ink1 = rgb(0xE8ECF4)
ctx.setFillColor(night); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

// The stars: seeded dots in the key wheel's colours, as on the store frames, fewer and fainter in the safe area.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
var rng = SplitMix64(state: 0x5EA2C4)
let k = CGFloat(W) / 1320
for _ in 0..<Int(140.0 * Double(W * H) / Double(1320 * 2868)) {
    let x = CGFloat.random(in: 0..<CGFloat(W), using: &rng), y = CGFloat.random(in: 0..<CGFloat(H), using: &rng)
    let size = (2 + 5 * pow(CGFloat.random(in: 0...1, using: &rng), 2.5)) * k * 0.6
    var opacity = CGFloat.random(in: 0.18...0.5, using: &rng)
    let hue = CGFloat.random(in: 0..<1, using: &rng)
    if safe.insetBy(dx: -40, dy: -40).contains(CGPoint(x: x, y: y)) {
        if Bool.random(using: &rng) { continue }
        opacity *= 0.4
    }
    ctx.setFillColor(NSColor(calibratedHue: hue, saturation: 0.45, brightness: 1, alpha: opacity).cgColor)
    ctx.fillEllipse(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
}

// The panel: the two slices, scaled to the safe area's height, on the right of it.
let stats = raw.cropping(to: CGRect(x: 0, y: y0, width: raw.width, height: y1 - y0))!
let tryNext = raw.cropping(to: CGRect(x: 0, y: t0, width: raw.width, height: t1 - t0))!
let gap: CGFloat = 0
let rawHeight = CGFloat(stats.height + tryNext.height) + gap
let scale = safe.height / rawHeight
let panelW = CGFloat(raw.width) * scale
let panel = CGRect(x: safe.maxX - panelW, y: safe.minY, width: panelW, height: safe.height)
func draw(_ image: CGImage, in rect: CGRect) {
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY); ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
    ctx.restoreGState()
}
let radius = 0.06 * panelW
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: panel, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.clip()
draw(stats, in: CGRect(x: panel.minX, y: panel.minY, width: panelW, height: CGFloat(stats.height) * scale))
draw(tryNext, in: CGRect(x: panel.minX, y: panel.minY + (CGFloat(stats.height) + gap) * scale, width: panelW, height: CGFloat(tryNext.height) * scale))
ctx.restoreGState()
ctx.setStrokeColor(rgb(0xFFFFFF, 0.10)); ctx.setLineWidth(3)
ctx.addPath(CGPath(roundedRect: panel.insetBy(dx: 1.5, dy: 1.5), cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.strokePath()

// The caption: Starhop Semibold, left-aligned, centred on the panel's height in the room left of it.
let url = URL(fileURLWithPath: "Tools/promo/face/fonts/Starhop-Semibold.otf")
guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else {
    fatalError("Starhop Semibold isn't built: run Tools/promo/face/build.sh --full")
}
let room = panel.minX - safe.minX - 110
let lines = (ProcessInfo.processInfo.environment["CAPTION"] ?? "Will these two mix?|Here's why").split(separator: "|").map(String.init)
var size: CGFloat = 150
func line(_ s: String, _ size: CGFloat) -> CTLine {
    let font = CTFontCreateWithFontDescriptor(d, size * 0.952, nil)
    return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink1]))
}
while lines.map({ CTLineGetTypographicBounds(line($0, size), nil, nil, nil) }).max()! > room { size -= 2 }
let lh = size * 1.04
var y = safe.midY - lh * CGFloat(lines.count) / 2 + size * 0.8
for s in lines {
    ctx.saveGState()
    ctx.translateBy(x: safe.minX, y: y); ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = .zero
    CTLineDraw(line(s, size), ctx)
    ctx.restoreGState()
    y += lh
}
print("caption at \(Int(size)) px; panel \(Int(panel.width))x\(Int(panel.height)) at x \(Int(panel.minX)), slices scaled \(String(format: "%.3f", scale))")

let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dst, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dst)
