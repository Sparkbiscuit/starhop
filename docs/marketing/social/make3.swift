import AppKit
import CoreGraphics

// Usage: swift make3.swift <og.png> <sky-wide.webp> <outdir>
// Banners from the app's own card-free render (build/storeshots/raw/banner/og.png: links view, the lit route,
// no selection card) over the site's approved sky. Second pass after the art director's gate (2026-12-01).
let a = CommandLine.arguments
func load(_ p: String) -> CGImage { NSImage(contentsOfFile: p)!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }
let map = load(a[1]), sky = load(a[2]), out = a[3]
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
func rgba(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
func gray(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
}
func save(_ ctx: CGContext, _ name: String) {
    try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}
func skyGround(_ ctx: CGContext, _ W: Int, _ H: Int) {
    let s = max(CGFloat(W) / CGFloat(sky.width), CGFloat(H) / CGFloat(sky.height))
    let w = CGFloat(sky.width) * s, h = CGFloat(sky.height) * s
    ctx.draw(sky, in: CGRect(x: (CGFloat(W) - w) / 2, y: (CGFloat(H) - h) / 2, width: w, height: h))
}
let bw = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 1, alpha: 1)] as CFArray, locations: [0, 1])!

// Draw the map render at scale s, its top-left at (x, top) from the canvas top. Its own edges fade over `fade`
// (scaled px), and source rows above `hideAbove` are hidden, fading in until `showFrom`, so labels near a crop
// fade out instead of being cut.
func place(_ ctx: CGContext, H: Int, s: CGFloat, x: CGFloat, top: CGFloat, fade: CGFloat, hideAbove: CGFloat = 0, showFrom: CGFloat = 0) {
    let W = CGFloat(map.width) * s, Hh = CGFloat(map.height) * s
    let m = gray(Int(W), Int(Hh))
    m.setFillColor(gray: 1, alpha: 1); m.fill(CGRect(x: 0, y: 0, width: W, height: Hh))
    m.setBlendMode(.multiply)
    func band(_ r: CGRect, _ from: CGPoint, _ to: CGPoint) { m.saveGState(); m.clip(to: r); m.drawLinearGradient(bw, start: from, end: to, options: []); m.restoreGState() }
    band(CGRect(x: 0, y: 0, width: fade, height: Hh), CGPoint(x: 0, y: 0), CGPoint(x: fade, y: 0))
    band(CGRect(x: W - fade, y: 0, width: fade, height: Hh), CGPoint(x: W, y: 0), CGPoint(x: W - fade, y: 0))
    band(CGRect(x: 0, y: 0, width: W, height: fade), CGPoint(x: 0, y: 0), CGPoint(x: 0, y: fade))
    band(CGRect(x: 0, y: Hh - fade, width: W, height: fade), CGPoint(x: 0, y: Hh), CGPoint(x: 0, y: Hh - fade))
    if showFrom > 0 { // CG y counts up from the bottom
        let yHide = Hh - hideAbove * s, yShow = Hh - showFrom * s
        m.setFillColor(gray: 0, alpha: 1); m.fill(CGRect(x: 0, y: yHide, width: W, height: Hh - yHide))
        band(CGRect(x: 0, y: yShow, width: W, height: yHide - yShow), CGPoint(x: 0, y: yHide), CGPoint(x: 0, y: yShow))
    }
    let r = CGRect(x: x, y: CGFloat(H) - top - Hh, width: W, height: Hh)
    ctx.saveGState(); ctx.clip(to: r, mask: m.makeImage()!); ctx.setBlendMode(.lighten); ctx.draw(map, in: r); ctx.restoreGState() // lighten: the render's dark ground drops out, only stars, lines and names land on the sky
}
// og.png facts (1200x630): the lit route runs from Velvet Static's star (821+46, 189) to Tidewater's (776, 458);
// the route's middle is x 821, y 323. Map labels span y 58 to 490.
let rTop: CGFloat = 189, rBot: CGFloat = 458, rX: CGFloat = 821, rMid: CGFloat = 323

// X header 1500x500: route 55% of the height, at x 920 (right of centre, clear of the avatar). Its middle sits at
// y 285, a little below centre, so every name above the route (from y 58 in the source) clears the top edge.
do {
    let W = 1500, H = 500, ctx = rgba(W, H); skyGround(ctx, W, H)
    let s = 0.55 * CGFloat(H) / (rBot - rTop)
    place(ctx, H: H, s: s, x: 920 - rX * s, top: 285 - rMid * s, fade: 110)
    save(ctx, "x-header-1500x500.png")
}
// YouTube 2560x1440: the route, with the names at both ends (source y 164 to 483), fills the 1546x423 safe area
// with a small margin (route about 336 px), centred in it; sky everywhere else.
do {
    let W = 2560, H = 1440, ctx = rgba(W, H); skyGround(ctx, W, H)
    let s: CGFloat = 1.25
    place(ctx, H: H, s: s, x: CGFloat(W) / 2 - rX * s, top: CGFloat(H) / 2 - rMid * s, fade: 200)
    save(ctx, "youtube-banner-2560x1440.png")
}
print("done")
