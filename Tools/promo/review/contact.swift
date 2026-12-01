// A contact sheet for reviewing frames at a glance, without ImageMagick or PIL. Not part of the promo kit (run.sh
// compiles only Tools/promo/*.swift, not this folder).
//   swift Tools/promo/review/contact.swift out.png <cellHeight> <columns> frame1.png frame2.png ...
// Each frame is scaled to cellHeight tall, 24px apart, on a dark ground.
import AppKit
let a = CommandLine.arguments
let out = a[1], ch = Double(a[2])!, cols = Int(a[3])!
let imgs = a[4...].map { NSImage(contentsOfFile: $0)!.cgImage(forProposedRect: nil, context: nil, hints: nil)! }
let g = 24.0
let ws = imgs.map { Double($0.width) * ch / Double($0.height) }
let rows = (imgs.count + cols - 1) / cols
var rowW = [Double](repeating: g, count: rows)
for (i, w) in ws.enumerated() { rowW[i / cols] += w + g }
let W = Int(rowW.max()!), H = Int(Double(rows) * (ch + g) + g)
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
ctx.setFillColor(CGColor(red: 0.07, green: 0.075, blue: 0.1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
ctx.interpolationQuality = .high
var x = g
for (i, img) in imgs.enumerated() {
    let r = i / cols
    if i % cols == 0 { x = (Double(W) - rowW[r]) / 2 + g }
    let y = Double(H) - Double(r + 1) * (ch + g)
    ctx.draw(img, in: CGRect(x: x, y: y, width: ws[i], height: ch))
    x += ws[i] + g
}
try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
