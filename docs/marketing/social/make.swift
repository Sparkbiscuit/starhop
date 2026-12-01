import AppKit
import CoreGraphics

// Usage: swift make.swift <header-5244.png> <icon-1024.png> <outdir>
let args = CommandLine.arguments
let header = NSImage(contentsOfFile: args[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let icon = NSImage(contentsOfFile: args[2])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let out = args[3]

func context(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
func save(_ ctx: CGContext, _ name: String) {
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}
// Background: the header's own corner colour.
let probe = context(1, 1)
probe.draw(header.cropping(to: CGRect(x: 20, y: header.height - 40, width: 20, height: 20))!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
let px = probe.data!.assumingMemoryBound(to: UInt8.self)
let bg = CGColor(srgbRed: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)

// Faint background stars so faded edges stay sky, not flat fill.
func stars(_ ctx: CGContext, _ w: Int, _ h: Int, _ n: Int) {
    var seed: UInt64 = 42
    func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10000) / 10000 }
    for _ in 0..<n {
        let x = rnd() * CGFloat(w), y = rnd() * CGFloat(h), r = 0.6 + rnd() * 1.4, a = 0.15 + rnd() * 0.35
        ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.9, blue: 1, alpha: a))
        ctx.fillEllipse(in: CGRect(x: x, y: y, width: r * 2, height: r * 2))
    }
}
// Draw `img` into rect, then fade its edges into the background.
func placeFaded(_ ctx: CGContext, _ img: CGImage, _ r: CGRect, fade: CGFloat) {
    ctx.draw(img, in: r)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let clear = bg.copy(alpha: 0)!
    let g = CGGradient(colorsSpace: space, colors: [bg, clear] as CFArray, locations: [0, 1])!
    // CG origin is bottom-left: r.maxY is the image's top edge.
    ctx.saveGState(); ctx.clip(to: CGRect(x: r.minX, y: r.maxY - fade, width: r.width, height: fade))
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.maxY - fade), options: []); ctx.restoreGState()
    ctx.saveGState(); ctx.clip(to: CGRect(x: r.minX, y: r.minY, width: fade, height: r.height))
    ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: 0), end: CGPoint(x: r.minX + fade, y: 0), options: []); ctx.restoreGState()
    ctx.saveGState(); ctx.clip(to: CGRect(x: r.maxX - fade, y: r.minY, width: fade, height: r.height))
    ctx.drawLinearGradient(g, start: CGPoint(x: r.maxX, y: 0), end: CGPoint(x: r.maxX - fade, y: 0), options: []); ctx.restoreGState()
}

// YouTube banner, 2560x1440. The lit route (header px y 436 to 1487, x centre 2564) sits in the 1546x423 safe zone.
do {
    let W = 2560, H = 1440
    let ctx = context(W, H)
    ctx.setFillColor(bg); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    stars(ctx, W, H, 520)
    let s: CGFloat = 0.36 // route 1051 px tall becomes 378
    let iw = CGFloat(header.width) * s, ih = CGFloat(header.height) * s
    let routeMidX = 2564 * s, routeMidY = (436 + 1487) / 2 * s // from the image's top
    let x = CGFloat(W) / 2 - routeMidX
    let topY = CGFloat(H) / 2 - 10 - routeMidY // image top, measured from the canvas top
    placeFaded(ctx, header, CGRect(x: x, y: CGFloat(H) - topY - ih, width: iw, height: ih), fade: 220)
    save(ctx, "youtube-banner-2560x1440.png")
}
// X header, 1500x500: the constellation with the lit route, no card.
do {
    let W = 1500, H = 500
    let ctx = context(W, H)
    ctx.setFillColor(bg); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    stars(ctx, W, H, 160)
    let s: CGFloat = 0.40
    let iw = CGFloat(header.width) * s, ih = CGFloat(header.height) * s
    let x = CGFloat(W) / 2 - 2564 * s
    let topY = CGFloat(H) / 2 - (436 + 1487) / 2 * s
    placeFaded(ctx, header, CGRect(x: x, y: CGFloat(H) - topY - ih, width: iw, height: ih), fade: 140)
    save(ctx, "x-header-1500x500.png")
}
// Profile picture, 800x800: the icon without its rounded bevel, on its own night colour.
do {
    let S = 800
    let ctx = context(S, S)
    ctx.setFillColor(CGColor(srgbRed: 0.02745, green: 0.03922, blue: 0.07843, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: S, height: S))
    let crop = icon.cropping(to: CGRect(x: 72, y: 72, width: 880, height: 880))!
    ctx.draw(crop, in: CGRect(x: 0, y: 0, width: S, height: S))
    save(ctx, "profile-800.png")
}
print("done")
