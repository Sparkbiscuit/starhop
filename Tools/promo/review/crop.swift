// A full-size crop of one region, for measuring and for reading a detail a contact sheet hides.
//   swift Tools/promo/review/crop.swift in.png out.png <x> <y> <w> <h> <scale>   (pixels from the top left)
import AppKit
let a = CommandLine.arguments
let img = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let r = CGRect(x: Double(a[3])!, y: Double(a[4])!, width: Double(a[5])!, height: Double(a[6])!)
let c = img.cropping(to: r)!
let s = Double(a[7])!
let ctx = CGContext(data: nil, width: Int(r.width * s), height: Int(r.height * s), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
ctx.interpolationQuality = .high
ctx.draw(c, in: CGRect(x: 0, y: 0, width: r.width * s, height: r.height * s))
try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
