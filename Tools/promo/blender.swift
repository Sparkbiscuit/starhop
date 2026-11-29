// The Blender look-dev sheet (look-dev only until Nick's storyboard; Tools/promo/blender/lookdev.py renders the
// frames into build/blender/). Each look board frame (drawn flat by this kit) beside the same look as a real
// volume, lit from inside by its stars, with what each frame cost to render, and four frames of the push in.
import SwiftUI

struct LookdevSheet: View {
    var root: URL
    var times: [String: String]
    static let size = CGSize(width: 2120, height: 1420)
    func img(_ rel: String) -> CGImage? { loadImage(root.appending(path: rel).path) }
    var body: some View {
        Canvas { ctx, size in
            let gap = 40.0, cw = (size.width - 4 * gap) / 3, ch = cw * 9 / 16
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(.sRGB, red: 0.075, green: 0.08, blue: 0.095)))
            ctx.draw(Text("Trailer look-dev: the look board as a real volume").font(.system(size: 44, weight: .semibold)).foregroundColor(Ink.ink1),
                     at: CGPoint(x: gap, y: 62), anchor: .leading)
            ctx.draw(Text("Blender 5.3 on the M2 Max's GPU. Test sizes; times are per frame. No production before the storyboard.")
                .font(.system(size: 26)).foregroundColor(Ink.ink2), at: CGPoint(x: gap, y: 108), anchor: .leading)
            let rows: [[(String, String, String)]] = [
                [("docs/marketing/store/promo/look-deep.png", "A Deep field, flat (the look board)", ""),
                 ("build/blender/deep-cycles.png", "As a volume, Cycles", times["deep-cycles"] ?? ""),
                 ("build/blender/deep-eevee.png", "As a volume, EEVEE", times["deep-eevee"] ?? "")],
                [("docs/marketing/store/promo/look-drop.png", "D The drop, flat (the look board)", ""),
                 ("build/blender/drop-cycles.png", "As a volume, Cycles", times["drop-cycles"] ?? ""),
                 ("build/blender/deep-cycles-1080.png", "A at 1920 × 1080, Cycles, 32 samples", times["deep-1080"] ?? "")],
            ]
            var y = 150.0
            for row in rows {
                for (i, cell) in row.enumerated() {
                    let x = gap + Double(i) * (cw + gap)
                    if let im = img(cell.0) {
                        ctx.draw(Image(decorative: im, scale: 1).interpolation(.high), in: CGRect(x: x, y: y, width: cw, height: ch))
                    }
                    ctx.draw(Text(cell.1).font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink1),
                             at: CGPoint(x: x, y: y + ch + 32), anchor: .leading)
                    if !cell.2.isEmpty {
                        ctx.draw(Text(cell.2).font(.system(size: 24)).foregroundColor(Ink.ink2), at: CGPoint(x: x + cw, y: y + ch + 32), anchor: .trailing)
                    }
                }
                y += ch + 80
            }
            // The push in, four frames.
            let fw = (size.width - 5 * gap) / 4, fh = fw * 9 / 16
            ctx.draw(Text("The push in (A), Cycles at 640 × 360: frames 1, 16, 32 and 48 of 2 seconds").font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink1),
                     at: CGPoint(x: gap, y: y + 10), anchor: .leading)
            ctx.draw(Text(times["move"] ?? "").font(.system(size: 24)).foregroundColor(Ink.ink2), at: CGPoint(x: size.width - gap, y: y + 10), anchor: .trailing)
            for (i, f) in [0, 15, 31, 47].enumerated() {
                if let im = img(String(format: "build/blender/move-cycles/%04d.png", f)) {
                    ctx.draw(Image(decorative: im, scale: 1).interpolation(.high), in: CGRect(x: gap + Double(i) * (fw + gap), y: y + 40, width: fw, height: fh))
                }
            }
        }
    }
}

@MainActor func renderLookdevSheet(_ which: String, out: URL) {
    guard which == "lookdev" else { return }   // only on request: it needs build/blender's renders
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    // Times from build/blender/lookdev.log ("RENDERED build/blender/x.png in 27.7s", "MOVE 48 frames in 300s").
    var times: [String: String] = [:]
    if let log = try? String(contentsOf: root.appending(path: "build/blender/lookdev.log"), encoding: .utf8) {
        for line in log.split(separator: "\n") {
            let parts = line.split(separator: " ")
            if parts.first == "RENDERED", parts.count >= 4, !parts[1].contains("/move-") {
                let name = (parts[1] as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: "")
                let key = name == "deep-cycles-1080" ? "deep-1080" : name
                times[key] = "\(parts[3]) a frame"
            } else if parts.first == "MOVE", parts.count >= 5, times["move"] == nil {   // the first is Cycles
                let secs = Double(parts[4].dropLast()) ?? 0
                times["move"] = String(format: "%.1fs a frame", secs / (Double(parts[1]) ?? 1))
            }
        }
    }
    writePNG(LookdevSheet(root: root, times: times), points: LookdevSheet.size, scale: 1, to: out.appending(path: "lookdev-sheet.png"))
}
