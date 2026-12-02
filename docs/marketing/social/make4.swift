import AppKit
import CoreGraphics

// Usage: swift make4.swift <icon-1024.png> <x-header.png> <youtube-banner.png> <outdir>
// 1. The profile picture the art director asked for (2026-12-01): the app icon at full bleed, 800 px, nothing added.
//    Its rounded corners sit outside every round crop; they're filled with the icon's own night colour, not left clear.
// 2. A preview sheet for Nick: the X header with the avatar where X puts it, the YouTube safe strip, and the profile
//    as a circle at 400, 96 and 48 px.
let a = CommandLine.arguments
func load(_ p: String) -> CGImage { NSImage(contentsOfFile: p)!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }
let icon = load(a[1]), xh = load(a[2]), yt = load(a[3]), out = a[4]
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
func rgba(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
func save(_ ctx: CGContext, _ name: String) {
    try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}
let night = CGColor(srgbRed: 0.02745, green: 0.03922, blue: 0.07843, alpha: 1)

let p = rgba(800, 800)
p.setFillColor(night); p.fill(CGRect(x: 0, y: 0, width: 800, height: 800))
p.interpolationQuality = .high
p.draw(icon, in: CGRect(x: 0, y: 0, width: 800, height: 800))
save(p, "profile-800.png")
let profile = p.makeImage()!

// Preview sheet, 1600 wide. CG's origin is bottom-left, so rows are laid out from the top with `fromTop`.
let W = 1600, H = 1640, s = rgba(W, H)
s.setFillColor(CGColor(srgbRed: 0.93, green: 0.93, blue: 0.95, alpha: 1)); s.fill(CGRect(x: 0, y: 0, width: W, height: H))
func fromTop(_ y: CGFloat, _ h: CGFloat) -> CGFloat { CGFloat(H) - y - h }
func circle(_ img: CGImage, _ x: CGFloat, _ yTop: CGFloat, _ d: CGFloat, ring: Bool) {
    let r = CGRect(x: x, y: fromTop(yTop, d), width: d, height: d)
    if ring { s.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); s.fillEllipse(in: r.insetBy(dx: -4, dy: -4)) }
    s.saveGState(); s.addEllipse(in: r); s.clip(); s.interpolationQuality = .high; s.draw(img, in: r); s.restoreGState()
}
// Row 1: X header at 1500x500 as X lays it out (avatar at bottom left, overlapping the header's lower edge).
let xr = CGRect(x: 50, y: fromTop(50, 500), width: 1500, height: 500)
s.draw(xh, in: xr)
circle(profile, 50 + 30, 50 + 500 - 100, 200, ring: true)
// Row 2: the YouTube safe strip (1546x423 from the middle of 2560x1440), shown at full size.
let safe = yt.cropping(to: CGRect(x: (2560 - 1546) / 2, y: (1440 - 423) / 2, width: 1546, height: 423))!
s.draw(safe, in: CGRect(x: 27, y: fromTop(680, 423), width: 1546, height: 423))
// Row 3: the profile as a circle at 400, 96 and 48 px.
circle(profile, 50, 1170, 400, ring: false)
circle(profile, 520, 1322, 96, ring: false)
circle(profile, 680, 1346, 48, ring: false)
save(s, "preview-sheet.png")
print("done")
