// One line of on-screen text for a pair clip (docs/marketing/plan.md: Nick mixing two named songs), drawn as a
// transparent frame-sized PNG that pair_clip.sh lays over the video. ffmpeg here has no drawtext, so CoreText draws
// it: SF Pro, white, straight on the picture with a soft shadow and never a plate (captions-on-content).
//
//   swiftc -O -o build/video/bin/pair-text Tools/video/pairs/pair_text.swift
//   TEXT="Glasshouse > Low Orbit" build/video/bin/pair-text <out.png> [width height]
//
// Env: TEXT; SIZE (px at 1080 wide, default 64); WEIGHT (semibold|medium|bold, default semibold); Y (the line's
// centre as a fraction of the height, default 0.17, clear of the apps' top bar); X (fraction, default 0.5) with
// ALIGN (center|left|right, default center); WIDTH (wrap width as a fraction, default 0.82); OPACITY (default 1).
import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
let env = ProcessInfo.processInfo.environment
guard a.count >= 2, let text = env["TEXT"], !text.isEmpty else { fatalError("usage: TEXT=... pair-text <out.png> [w h]") }
let W = a.count > 3 ? Int(a[2])! : 1080, H = a.count > 3 ? Int(a[3])! : 1920
let k = CGFloat(W) / 1080
let size = CGFloat(Double(env["SIZE"] ?? "64")!) * k
let weight: NSFont.Weight = ["medium": .medium, "bold": .bold][env["WEIGHT"] ?? ""] ?? .semibold
let align = env["ALIGN"] ?? "center"
let cx = CGFloat(Double(env["X"] ?? "0.5")!) * CGFloat(W)
let cy = CGFloat(Double(env["Y"] ?? "0.17")!) * CGFloat(H)
let maxW = CGFloat(Double(env["WIDTH"] ?? "0.82")!) * CGFloat(W)
let opacity = CGFloat(Double(env["OPACITY"] ?? "1")!)

let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let para = NSMutableParagraphStyle()
para.alignment = align == "left" ? .left : align == "right" ? .right : .center
para.lineBreakMode = .byWordWrapping
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: size, weight: weight),
    .foregroundColor: NSColor(white: 1, alpha: opacity), .paragraphStyle: para, .kern: -size * 0.005,
]
let s = NSAttributedString(string: text, attributes: attrs)
let fs = CTFramesetterCreateWithAttributedString(s)
let fit = CTFramesetterSuggestFrameSizeWithConstraints(fs, CFRange(), nil, CGSize(width: maxW, height: .greatestFiniteMagnitude), nil)
let ox: CGFloat = align == "left" ? cx : align == "right" ? cx - maxW : cx - maxW / 2
let rect = CGRect(x: ox, y: CGFloat(H) - cy - ceil(fit.height) / 2, width: maxW, height: ceil(fit.height))
ctx.setShadow(offset: CGSize(width: 0, height: -2 * k), blur: 14 * k, color: NSColor.black.withAlphaComponent(0.6).cgColor)
CTFrameDraw(CTFramesetterCreateFrame(fs, CFRange(), CGPath(rect: rect, transform: nil), nil), ctx)

let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dst, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dst)
