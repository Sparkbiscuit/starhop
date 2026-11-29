// Batch 4: the trailer storyboard sheet Nick sketches into (a PDF, pre-filled from video.md's trailer beat map),
// and the App Store preview board (video.md's beat map as frames, from real screens).
import SwiftUI

// MARK: - The storyboard sheet

struct Beat {
    var shot: String, bars: String, time: String, screen: String, camera: String, caption: String
}

/// video.md's trailer beat map. Camera is left as a suggestion in grey for Nick to keep or cross out.
let trailerBeats: [Beat] = [
    Beat(shot: "1", bars: "1 to 2", time: "0:00", screen: "Black. One star per beat in a key colour (eight), then the field fades up", camera: "Locked off, then a slow push", caption: "Every DJ keeps notes"),
    Beat(shot: "2", bars: "3 to 4", time: "0:04", screen: "Jot floats in; \"Say It Slower > Cherry Lights\" types on; flames fill one per beat", camera: "Slow drift toward the sheet", caption: "Save the mixes that work"),
    Beat(shot: "3", bars: "5 to 6", time: "0:09", screen: "Pull back: the pair becomes a line on the Star Map; the gold line draws across bar 6", camera: "Pull back, screen into sky", caption: "Your transitions, mapped"),
    Beat(shot: "4", bars: "7 to 8", time: "0:13", screen: "Booth: Now is Say It Slower, Up Next Cherry Lights. Bar 8 beat 3: the echo; stars stream in", camera: "Hold, then a creep in", caption: "Know your next mix, mid-set (Pro)"),
    Beat(shot: "5", bars: "9", time: "0:17", screen: "The drop. Mixed In fires on beat 1; hard cut wide", camera: "Fly along the gold arc", caption: "(none)"),
    Beat(shot: "6", bars: "9 to 10", time: "0:17", screen: "Into the Star Map; Tidewater to Velvet Static lights one hop per beat", camera: "Track along the route", caption: "Find the way to any request (Pro)"),
    Beat(shot: "7", bars: "11 to 12", time: "0:21", screen: "One Song on Glasshouse; bar 12 beat 1 a card is tapped, the map refocuses", camera: "Push in, refocus", caption: "See where every song leads"),
    Beat(shot: "8", bars: "13 to 14", time: "0:25", screen: "Glasshouse's Song page; \"124 BPM\" then \"9A\" set on beats in key colour", camera: "Slow slide sideways", caption: "Every song gets its BPM and key"),
    Beat(shot: "9", bars: "15 to 16", time: "0:29", screen: "Keys: the glide onto the wheel, then the wheel turns 30° a bar", camera: "Orbit the wheel", caption: "Mix in key, by eye"),
    Beat(shot: "10", bars: "17 to 18", time: "0:33", screen: "\"Friday at Kiln\": the flow chart draws on and scrolls", camera: "Follow the chart", caption: "Plan the set, check every mix"),
    Beat(shot: "11", bars: "19 to 20", time: "0:37", screen: "iPhone, iPad, Mac slide into a row, one per beat; bar 20 the Duo folds to 110°", camera: "Wide, then into the fold", caption: "On iPhone, iPad and Mac"),
    Beat(shot: "12", bars: "21 to 22", time: "0:40", screen: "Paste Notes: five lines become transitions, one per beat", camera: "Locked off", caption: "Bring the notes you already have"),
    Beat(shot: "13", bars: "23", time: "0:44", screen: "Pull back into the sky; every screen becomes a star; the gold line joins them", camera: "Long pull back", caption: "(none)"),
    Beat(shot: "14", bars: "24", time: "0:46", screen: "With the last stab: the end card; ring-out to about 50 s", camera: "Still", caption: "(end card)"),
]

/// One US Letter landscape page (792 × 612pt) of four panels. Every panel is the same fixed size on every page: a
/// 16:9 sketch box of a fixed frame (an aspect-fit box in a flexible stack shrank when a long line wrapped, so boxes
/// on one page differed), then four fields of fixed height, "On screen" taking two lines and the rest one.
enum StoryLayout {
    static let column = 326.0, box = CGSize(width: 326, height: 326 * 9 / 16), gutter = 60.0, rowGap = 16.0
    static let label = 54.0, line = 11.5, gap = 3.0
    static let fieldHeights: [Double] = [line + 2, line * 2 + 2, line + 2, line + 2]
    static var panel: Double { box.height + 5 + fieldHeights.reduce(0, +) + gap * 3 }
}

struct StoryPage: View {
    var beats: [Beat?]
    var page: Int, pages: Int
    var body: some View {
        let ink = Color(white: 0.1), soft = Color(white: 0.55), rule = Color(white: 0.75)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Starhop trailer: storyboard").font(.system(size: 15, weight: .bold, design: .serif))
                Spacer()
                Text("Sketch in the boxes; cross out or rewrite anything. Grey is a suggestion.  \(page) of \(pages)").font(.system(size: 9)).foregroundColor(soft)
            }
            VStack(alignment: .leading, spacing: StoryLayout.rowGap) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(alignment: .top, spacing: StoryLayout.gutter) {
                        ForEach(0..<2, id: \.self) { col in
                            panel(beats[row * 2 + col], ink: ink, soft: soft, rule: rule)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, (792 - StoryLayout.column * 2 - StoryLayout.gutter) / 2).padding(.vertical, 18)
        .frame(width: 792, height: 612, alignment: .topLeading)
        .background(Color.white)
        .foregroundColor(ink)
    }
    func panel(_ b: Beat?, ink: Color, soft: Color, rule: Color) -> some View {
        VStack(alignment: .leading, spacing: StoryLayout.gap) {
            ZStack(alignment: .topLeading) {
                Rectangle().stroke(ink, lineWidth: 1)
                Text(b.map { "Shot \($0.shot)" } ?? "Shot").font(.system(size: 9, weight: .semibold)).padding(4)
            }
            .frame(width: StoryLayout.box.width, height: StoryLayout.box.height)
            .padding(.bottom, 2)
            field("Bars / beat", b.map { "\($0.bars)   (\($0.time))" } ?? "", lines: 1, ink: ink, rule: rule)
            field("On screen", b?.screen ?? "", lines: 2, ink: ink, rule: rule)
            field("Camera", b?.camera ?? "", lines: 1, ink: soft, rule: rule)
            field("Caption", b?.caption ?? "", lines: 1, ink: ink, rule: rule)
        }
        .frame(width: StoryLayout.column, height: StoryLayout.panel, alignment: .topLeading)
    }
    func field(_ label: String, _ value: String, lines: Int, ink: Color, rule: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).font(.system(size: 7.5, weight: .semibold)).foregroundColor(Color(white: 0.45)).frame(width: StoryLayout.label - 6, alignment: .leading)
            Text(value).font(.system(size: 8.5)).foregroundColor(ink).lineLimit(lines).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: StoryLayout.fieldHeights[lines == 2 ? 1 : 0], alignment: .top)
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 0.5) }
    }
}

/// Writes the sheet: the fourteen beats, then two blank pages for shots Nick adds.
@MainActor
func writeStoryboard(to url: URL) {
    var slots: [Beat?] = trailerBeats
    while slots.count % 4 != 0 { slots.append(nil) }
    slots += Array(repeating: nil, count: 8)
    let pages = slots.count / 4
    var box = CGRect(x: 0, y: 0, width: 792, height: 612)
    guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { fatalError("pdf") }
    for p in 0..<pages {
        let page = StoryPage(beats: Array(slots[p * 4..<p * 4 + 4]), page: p + 1, pages: pages)
        writePNG(page, points: CGSize(width: 792, height: 612), scale: 2, to: url.deletingLastPathComponent().appending(path: "storyboard-p\(p + 1).png"))
        let r = ImageRenderer(content: page)
        r.render { _, draw in
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
        }
    }
    pdf.closePDF()
    print("\(url.path) \(pages) pages")
}

// MARK: - The App Store preview board (iPhone)

struct PreviewBeat {
    var bar: String, time: String, music: String, shot: String, note: String, caption: [String], pro: Bool, held: Bool
}

/// video.md's preview beat map, each bar with the nearest real frame we have today (the takes replace them). Every
/// frame is the fictional demo library (`-StarhopDemoStore YES`); Booth's two come from the store capture's
/// preview-booth lines, and until they're shot the bar shows a plain "shot pending" panel, never a gate shot (gate
/// shots are Nick's real library).
let previewBeats: [PreviewBeat] = [
    PreviewBeat(bar: "1", time: "0:00", music: "Keys", shot: "raw:phone/01-sky.png", note: "The Star Map arriving", caption: ["Your transitions,", "mapped"], pro: false, held: false),
    PreviewBeat(bar: "3", time: "0:04", music: "+ kick, bass", shot: "raw:phone/05-onesong.png", note: "One Song opens on beat 1", caption: ["See where", "every song leads"], pro: false, held: false),
    PreviewBeat(bar: "5", time: "0:09", music: "The lead", shot: "raw:phone/preview-booth.png", note: "Booth: Now and Up Next", caption: ["Know your next mix,", "mid-set"], pro: true, held: false),
    PreviewBeat(bar: "7", time: "0:13", music: "The drop", shot: "raw:phone/preview-booth-mixed.png", note: "Mixed In fires on beat 1", caption: ["Know your next mix,", "mid-set"], pro: true, held: true),
    PreviewBeat(bar: "8", time: "0:15", music: "Full", shot: "raw:phone/02-route.png", note: "A hop lights per beat", caption: ["Find the way", "to any request"], pro: true, held: false),
    PreviewBeat(bar: "10", time: "0:19", music: "Full", shot: "raw:phone/03-song.png", note: "Glasshouse's Song page", caption: ["Every song gets", "its BPM and key"], pro: false, held: false),
    PreviewBeat(bar: "12", time: "0:23", music: "Full", shot: "raw:phone/08-keys.png", note: "Links glides to Keys", caption: ["Your library", "on the key wheel"], pro: false, held: false),
    PreviewBeat(bar: "13", time: "0:24", music: "Snare roll", shot: "raw:phone/07-jot.png", note: "A flame fills per beat", caption: ["Save a transition", "in seconds"], pro: false, held: false),
    PreviewBeat(bar: "14", time: "0:26", music: "Stab, ring", shot: "raw:phone/01-sky.png", note: "Cherry Lights' line lit", caption: ["Your transitions,", "mapped"], pro: false, held: false),
]

func previewShotPath(_ s: String) -> String {
    let shots = ProcessInfo.processInfo.environment["PROMO_SHOTS"] ?? "shots"
    if s.hasPrefix("raw:") { return "\(rawRoot)/\(s.dropFirst(4))" }
    return "\(shots)/\(s.dropFirst(6))"
}

/// One preview frame at its canvas (886 × 1920): the caption band (0 to 300) on the promo sky, the screen at 84%
/// from 300 down, cropped by the bottom. No gold line in the preview (visual-system.md).
struct PreviewFrame: View {
    var beat: PreviewBeat
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.night))
            drawFarStars(&ctx, size: size, seed: 300, boost: 2.2)
            drawNebula(&ctx, clouds: skyClouds([(0.0, 0.06, "9A", 1), (1.0, 0.08, "11A", 1), (0.5, 0.0, "10A", 0.5), (0.0, 0.5, "8A", 0.7), (1.0, 0.5, "12A", 0.7)], unit: size,
                                               sigma: w * 0.2, peak: 0.15, seed: 4), in: CGRect(origin: .zero, size: size), noisePeriod: w * 0.4)
            if let img = loadImage(previewShotPath(beat.shot)) {
                let sw = w * 0.84, sh = sw * Double(img.height) / Double(img.width)
                drawScreen(&ctx, img, in: CGRect(x: (w - sw) / 2, y: 300, width: sw, height: sh), radius: 152 * sw / 1109, edge: 2)
            } else {
                // Not shot yet: the screen's place, empty, and what goes there.
                let sw = w * 0.84, r = CGRect(x: (w - sw) / 2, y: 300, width: sw, height: size.height - 300 + 200)
                let shape = Path(roundedRect: r, cornerRadius: 152 * sw / 1109, style: .continuous)
                ctx.fill(shape, with: .color(Ink.night))
                ctx.stroke(shape, with: .color(.white.opacity(0.12)), lineWidth: 2)
                for (k, line) in ["Shot pending", beat.note, "from the demo library"].enumerated() {
                    ctx.draw(Text(line).font(.system(size: 30, weight: k == 0 ? .semibold : .regular)).foregroundColor(k == 0 ? Ink.ink1 : Ink.ink2),
                             at: CGPoint(x: w / 2, y: 300 + 480 + Double(k) * 44))
                }
            }
            drawCaption(&ctx, beat.caption, size: 62, pro: beat.pro, centerX: w / 2, centerY: 150, gap: 8)
        }
    }
}

/// All the beats in a row on one sheet, each with its bar, time, music and what happens.
struct PreviewBoard: View {
    var dir: URL
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            ctx.draw(Text("App Preview, iPhone: the beat map as frames (draft, real screens standing in for the takes)").font(.system(size: 30, weight: .semibold)).foregroundColor(Ink.ink1),
                     at: CGPoint(x: 24, y: 40), anchor: .leading)
            let n = Double(previewBeats.count), gap = 20.0
            let fw = (size.width - 48 - gap * (n - 1)) / n, fh = fw * 1920 / 886
            for (i, b) in previewBeats.enumerated() {
                let x = 24 + Double(i) * (fw + gap), y = 90.0
                if let img = loadImage(dir.appending(path: "preview-bar\(b.bar).png").path) {
                    ctx.draw(Image(decorative: img, scale: 1), in: CGRect(x: x, y: y, width: fw, height: fh))
                }
                let lines = ["Bar \(b.bar)  \(b.time)", b.music, b.note]
                for (k, l) in lines.enumerated() {
                    ctx.draw(Text(l).font(.system(size: k == 0 ? 20 : 17, weight: k == 0 ? .semibold : .regular)).foregroundColor(k == 0 ? Ink.ink1 : Ink.ink2),
                             at: CGPoint(x: x, y: y + fh + 26 + Double(k) * 26), anchor: .leading)
                }
            }
        }
    }
}
