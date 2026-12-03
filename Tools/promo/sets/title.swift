// A famous set's sky, titled (docs/marketing/playbook/skies.md, How one is made, step 4): the act, venue and date on
// the app's own sky export (Tools/promo/sets/app_sky.sh), in the app's own type (SF Pro, as the Star Map's title), white
// over grey, straight on the picture with a faint soft shadow and never a plate. Nothing else goes on the picture: no
// logo, no "visualized with Starhop", no availability line (Nick, 2026-12-03, voice.md). The block goes wherever the
// sky leaves room, and somewhere different from the last sky's (SHM Ultra 2013: left-aligned at the upper right).
//
//   swiftc -O -o build/promo/set-title Tools/promo/sets/title.swift
//   TITLE="Swedish House Mafia" SUB="Ultra Music Festival, Miami|24 March 2013" X=0.52 Y=0.055 WIDTH=0.44 SIZE=92 \
//       build/promo/set-title <sky.png> <out.png or .jpg>
//
// TITLE: the act. SUB: the lines under it, split by "|". X, Y: the block's top-left as fractions of the frame (with
// ALIGN=center, X is its centre). WIDTH: the wrap width as a fraction of the frame (default 0.9). SIZE: the title in
// pixels at 2160 wide (default 84; the lines under it are half that).
import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
let env = ProcessInfo.processInfo.environment
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil),
      let sky = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("no image") }
let W = sky.width, H = sky.height
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.draw(sky, in: CGRect(x: 0, y: 0, width: W, height: H))
let size = CGFloat(Double(env["SIZE"] ?? "84")!)
let center = env["ALIGN"] == "center"
let x0 = CGFloat(Double(env["X"] ?? "0.06")!) * CGFloat(W)
var y = CGFloat(Double(env["Y"] ?? "0.05")!) * CGFloat(H)       // from the top
let maxW = CGFloat(Double(env["WIDTH"] ?? "0.9")!) * CGFloat(W)

func draw(_ text: String, font: NSFont, color: NSColor, kern: CGFloat = 0) {
    let para = NSMutableParagraphStyle(); para.alignment = center ? .center : .left
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: para, .kern: kern]
    let s = NSAttributedString(string: text, attributes: attrs)
    let fs = CTFramesetterCreateWithAttributedString(s)
    let fit = CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRange(), nil, CGSize(width: maxW, height: .greatestFiniteMagnitude), nil)
    let ox = center ? x0 - maxW / 2 : x0
    let rect = CGRect(x: ox, y: CGFloat(H) - y - ceil(fit.height), width: maxW, height: ceil(fit.height))
    let frame = CTFramesetterCreateFrame(fs, CFRange(), CGPath(rect: rect, transform: nil), nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.03), blur: size * 0.35, color: NSColor.black.withAlphaComponent(0.55).cgColor)
    CTFrameDraw(frame, ctx)
    ctx.restoreGState()
    y += ceil(fit.height)
}
if let t = env["TITLE"] {
    draw(t, font: NSFont.systemFont(ofSize: size, weight: .semibold), color: NSColor(white: 0.97, alpha: 1), kern: -size * 0.01)
    y += size * 0.12
}
for line in (env["SUB"] ?? "").split(separator: "|") {
    draw(String(line), font: NSFont.systemFont(ofSize: size * 0.5, weight: .regular), color: NSColor(white: 0.70, alpha: 1))
    y += size * 0.04
}
let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL,
    (a[2].hasSuffix(".jpg") ? UTType.jpeg : UTType.png).identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dst, ctx.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
CGImageDestinationFinalize(dst)
