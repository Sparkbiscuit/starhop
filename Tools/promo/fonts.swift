// The title-font comparison (batch 2, Nick: "I don't adore the font on the promo titles... let's try a couple other
// versions and compare"). Four faces as a two-by-two, serif or sans by heavier or lighter, so the sheet answers
// whether it's the serif or the weight he doesn't like. All Apple's own families. Rounded (too friendly for a night
// tool) and SF Compact (no different from SF Pro at this size) were tried in the probe and dropped.
import SwiftUI

let comparedFaces: [CaptionFace] = [.newYorkBold, .newYorkRegular, .sfSemibold, .sfMedium]
/// Round 2 (Nick: "take C, but stylize the text to just slightly be more like A"): plain A and C, then C carrying
/// a little of A three ways.
let blendFaces: [CaptionFace] = [.newYorkBold, .sfSemibold, .sfDense, .sfContrast, .sfBlend]
/// Round 3: A and C3 as they were, then Starhop's own face in its three cuts.
let ownFaces: [CaptionFace] = [.newYorkBold, .sfBlend, .shFlare, .shWedge, .shCut]
/// Round 4: A as the reference, then three directions, each built on one rule.
let round4Faces: [CaptionFace] = [.newYorkBold, .r4Orbit, .r4Vega, .r4Atlas]
/// Round 5: A and D2 as they were, then D2 refined three ways, each moving one thing (all three finished alike).
let round5Faces: [CaptionFace] = [.newYorkBold, .r4Vega, .r5Sheared, .r5RoundA, .r5Display]
/// Round 6: A and round 5's three for reference, then the three combined and moved toward SF, two distances.
let round6Faces: [CaptionFace] = [.newYorkBold, .r5Sheared, .r5RoundA, .r5Display, .r6F1, .r6F2]

func faceNote(_ f: CaptionFace) -> String {
    switch f {
    case .newYorkBold: "Serif, heavier. What we have."
    case .newYorkRegular: "Serif, lighter: a star atlas's plate title."
    case .sfSemibold: "Sans, heavier. The app's own type."
    case .sfMedium: "Sans, lighter. The app's own type, quieter."
    case .sfDense: "Bolder and set tight: A's density."
    case .sfContrast: "Thick stems, thin bars: A's contrast."
    case .sfBlend: "A's density, rhythm and contrast, each lightly."
    case .shFlare: "Ours. Stems widen into their ends."
    case .shWedge: "Ours. New York's serifs as small wedges."
    case .shCut: "Ours. Plain stems; New York in the cuts."
    case .r4Orbit: "Circles and straight lines."
    case .r4Vega: "Built on the squircle."
    case .r4Atlas: "A serif, ending in stars."
    case .r5Base: "D2 with its joins, t and j finished."
    case .r5Sheared: "Every end cut on the t's slant."
    case .r5RoundA: "The a drawn like the o and the d."
    case .r5Display: "Heavier and tighter, nearer A."
    case .r6F1: "E1, E2 and E3 in one, a little nearer SF."
    case .r6F2: "The same, twice as far toward SF."
    default: ""
    }
}

enum FontPiece: String, CaseIterable {
    case store01 = "store-01", store02 = "store-02", socialCover = "social-cover"
    var title: String {
        switch self {
        case .store01: "Store frame 1"
        case .store02: "Store frame 2"
        case .socialCover: "Social cover (9:16)"
        }
    }
    var canvas: CGSize { self == .socialCover ? CGSize(width: 1080, height: 1920) : CGSize(width: 1206, height: 2622) }
    @MainActor func view(_ face: CaptionFace) -> AnyView {
        switch self {
        case .store01: AnyView(StoreFrame(index: 0, shot: storeShots[0], face: face))
        case .store02: AnyView(StoreFrame(index: 1, shot: storeShots[1], face: face))
        case .socialCover: AnyView(SocialPost(tall: true, face: face))
        }
    }
    /// What people see of it: a search result's 230px for a store frame; a profile grid's tile (the middle 4:5,
    /// about 130pt wide, so 260px) for the cover.
    var smallWidth: Double { self == .socialCover ? 260 : 230 }
    var smallLabel: String { self == .socialCover ? "As a profile grid shows it (the middle 4:5, 130pt)" : "At search-result size (230px wide)" }
}

struct FontSheet: View {
    var piece: FontPiece
    var dir: URL
    var faces: [CaptionFace] = comparedFaces
    var heading: String {
        faces == comparedFaces ? "the title in four faces" : faces == ownFaces ? "Starhop's own face" : "C with a little of A"
    }
    var subheading: String {
        if faces == comparedFaces { return "The same caption at the same apparent size. Only the face changes." }
        if faces == ownFaces {
            return "A and C3 as they were, then Starhop Display: drawn for us from nothing, one skeleton in three finishes."
        }
        return "A and C as they were, then C carrying a little of A three ways, all on SF Pro's own axes."
    }
    static func size(_ piece: FontPiece, count: Int = 4) -> CGSize {
        let cw = piece == .socialCover ? 470.0 : 520.0
        let big = cw * piece.canvas.height / piece.canvas.width
        let small = piece == .socialCover ? piece.smallWidth * 1350 / 1080 : piece.smallWidth * piece.canvas.height / piece.canvas.width
        return CGSize(width: Double(count) * cw + Double(count + 1) * 48, height: 150 + big + 130 + 90 + small + 70)
    }
    var body: some View {
        Canvas { ctx, size in
            let cw = piece == .socialCover ? 470.0 : 520.0, gap = 48.0
            let big = cw * piece.canvas.height / piece.canvas.width
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(.sRGB, red: 0.075, green: 0.08, blue: 0.095)))
            ctx.draw(Text("\(piece.title): \(heading)").font(.system(size: 44, weight: .semibold)).foregroundColor(Ink.ink1),
                     at: CGPoint(x: gap, y: 70), anchor: .leading)
            ctx.draw(Text(subheading).font(.system(size: 26)).foregroundColor(Ink.ink2),
                     at: CGPoint(x: gap, y: 116), anchor: .leading)
            let top = 150.0
            for (i, face) in faces.enumerated() {
                let x = gap + Double(i) * (cw + gap)
                if let img = loadImage(dir.appending(path: "\(piece.rawValue)-\(face.rawValue).png").path) {
                    ctx.draw(Image(decorative: img, scale: 1), in: CGRect(x: x, y: top, width: cw, height: big))
                    // Small: the store frame whole at search size; the cover's middle 4:5 at grid size.
                    let sw = piece.smallWidth
                    let sy = top + big + 130 + 90
                    if piece == .socialCover {
                        let crop = img.cropping(to: CGRect(x: 0, y: (1920 - 1350) / 2, width: 1080, height: 1350))!
                        ctx.draw(Image(decorative: crop, scale: 1), in: CGRect(x: x, y: sy, width: sw, height: sw * 1350 / 1080))
                    } else {
                        ctx.draw(Image(decorative: img, scale: 1).interpolation(.high), in: CGRect(x: x, y: sy, width: sw, height: sw * piece.canvas.height / piece.canvas.width))
                    }
                }
                let letter = faces == comparedFaces ? ["A", "B", "C", "D"][i]
                    : faces == ownFaces ? ["A", "C3", "S1", "S2", "S3"][i] : ["A", "C", "C1", "C2", "C3"][i]
                ctx.draw(Text("\(letter)  \(face.label)").font(.system(size: 30, weight: .semibold)).foregroundColor(Ink.ink1),
                         at: CGPoint(x: x, y: top + big + 46), anchor: .leading)
                ctx.draw(Text(faceNote(face)).font(.system(size: 24)).foregroundColor(Ink.ink2),
                         at: CGPoint(x: x, y: top + big + 88), anchor: .leading)
            }
            ctx.draw(Text(piece.smallLabel).font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink2),
                     at: CGPoint(x: gap, y: top + big + 130 + 48), anchor: .leading)
        }
    }
}

/// Round 4's sheet: store frame 1 in each face, at full size and at search size, and the wordmark large and small.
/// Round 5 uses it too, with its own titles and a last row showing the finish all three refinements share.
struct Round4Sheet: View {
    var dir: URL
    var faces: [CaptionFace] = round4Faces
    var title = "Store frame 1: Starhop's own face, round 4"
    var subtitle = "A as it is, then three directions drawn for us from nothing. Each is built on one rule that every letter follows."
    var letters = ["A", "D1", "D2", "D3"]
    var notes: [String?] = []
    /// Before and after, large: the letters a refinement round finished in every face.
    var finish: (before: CaptionFace, after: CaptionFace, text: String)? = nil
    /// The finish row's word and the captions under its two.
    var finishWord = "ndatje"
    var finishCaptions = ("D2, round 4", "Round 5, under all three")
    static let cw = 520.0, gap = 56.0
    static var big: Double { cw * 2622 / 1206 }
    static let finishHeight = 330.0
    static func size(count: Int, finish: Bool = false) -> CGSize {
        CGSize(width: Double(count) * cw + Double(count + 1) * gap,
               height: 150 + big + 130 + 70 + 230 * 2622 / 1206 + 70 + 70 + 180 + 60 + (finish ? finishHeight : 0))
    }
    var body: some View {
        Canvas { ctx, size in
            let cw = Self.cw, gap = Self.gap, big = Self.big
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(.sRGB, red: 0.075, green: 0.08, blue: 0.095)))
            ctx.draw(Text(title).font(.system(size: 44, weight: .semibold)).foregroundColor(Ink.ink1),
                     at: CGPoint(x: gap, y: 70), anchor: .leading)
            ctx.draw(Text(subtitle).font(.system(size: 26)).foregroundColor(Ink.ink2), at: CGPoint(x: gap, y: 116), anchor: .leading)
            let top = 150.0
            let small = 230 * 2622 / 1206.0
            let sy = top + big + 130 + 70
            let wy = sy + small + 70 + 70
            ctx.draw(Text("At search-result size (230px wide)").font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink2),
                     at: CGPoint(x: gap, y: sy - 34), anchor: .leading)
            ctx.draw(Text("As the wordmark").font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink2),
                     at: CGPoint(x: gap, y: wy - 34), anchor: .leading)
            for (i, face) in faces.enumerated() {
                let x = gap + Double(i) * (cw + gap)
                if let img = loadImage(dir.appending(path: "store-01-\(face.rawValue).png").path) {
                    ctx.draw(Image(decorative: img, scale: 1), in: CGRect(x: x, y: top, width: cw, height: big))
                    ctx.draw(Image(decorative: img, scale: 1).interpolation(.high), in: CGRect(x: x, y: sy, width: 230, height: small))
                }
                let letter = letters[i]
                ctx.draw(Text("\(letter)  \(face.label)").font(.system(size: 30, weight: .semibold)).foregroundColor(Ink.ink1),
                         at: CGPoint(x: x, y: top + big + 46), anchor: .leading)
                let note = i < notes.count ? notes[i] ?? faceNote(face) : faceNote(face)
                ctx.draw(Text(note).font(.system(size: 24)).foregroundColor(Ink.ink2),
                         at: CGPoint(x: x, y: top + big + 88), anchor: .leading)
                // The wordmark: large, and at a nav bar's size beside the small frame.
                let wm = Text("Starhop").font(face.font(92 * face.scale)).foregroundColor(Ink.ink1)
                ctx.draw(wm, at: CGPoint(x: x, y: wy + 70), anchor: .leading)
                let wmSmall = Text("Starhop").font(face.font(30 * face.scale)).foregroundColor(Ink.ink1)
                ctx.draw(wmSmall, at: CGPoint(x: x + 230 + 36, y: sy + 40), anchor: .leading)
            }
            if let finish {
                let fy = wy + 70 + 180
                ctx.draw(Text(finish.text).font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink2),
                         at: CGPoint(x: gap, y: fy - 34), anchor: .leading)
                let half = (size.width - gap * 2) / 2
                for (k, face) in [finish.before, finish.after].enumerated() {
                    let x = gap + Double(k) * half
                    ctx.draw(Text(finishWord).font(face.font(190 * face.scale)).foregroundColor(Ink.ink1),
                             at: CGPoint(x: x, y: fy + 120), anchor: .leading)
                    ctx.draw(Text(k == 0 ? finishCaptions.0 : finishCaptions.1).font(.system(size: 24)).foregroundColor(Ink.ink2),
                             at: CGPoint(x: x, y: fy + 262), anchor: .leading)
                }
            }
        }
    }
}

/// The finished face for Nick: its whole character set, the first two store frames set in it, and the store's
/// captions as a list.
struct FaceSheet: View {
    var dir: URL
    static let gap = 64.0, colW = 1380.0, fw = 560.0, fgap = 40.0
    static var fh: Double { fw * 2622 / 1206 }
    static let size = CGSize(width: gap * 3 + colW + fw * 2 + fgap, height: 2110)
    static let letters = ["ABCDEFGHIJKLM", "NOPQRSTUVWXYZ", "abcdefghijklm", "nopqrstuvwxyz"]
    /// The figures set solid; the marks a space apart, as a specimen shows them (the three dashes otherwise read as one rule).
    static let marks = ["0123456789", ". , : ; ! ? ' \" ‘ ’ “ ”", "- – — ( ) [ ] { } / \\ | _", "+ = × < > * · • … → ←", "≈ # % $ & @"]
    static let captions = ["Your transitions, mapped", "Every song gets its BPM and key", "Know your next mix, mid-set",
                           "See where every song leads", "Plan the set, check every mix", "Save a transition in seconds",
                           "Your library on the key wheel", "Paste the notes you already have"]
    var body: some View {
        Canvas { ctx, size in
            let gap = Self.gap, face = CaptionFace.starhop
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(.sRGB, red: 0.075, green: 0.08, blue: 0.095)))
            ctx.draw(Text("Starhop, the face").font(.system(size: 44, weight: .semibold)).foregroundColor(Ink.ink1),
                     at: CGPoint(x: gap, y: 70), anchor: .leading)
            ctx.draw(Text("Round 6's F2, finished: every capital, the figures and the punctuation, drawn by its rules. Semibold, 105 characters.")
                        .font(.system(size: 26)).foregroundColor(Ink.ink2), at: CGPoint(x: gap, y: 116), anchor: .leading)
            func label(_ t: String, _ x: Double, _ y: Double) {
                ctx.draw(Text(t).font(.system(size: 26, weight: .semibold)).foregroundColor(Ink.ink2), at: CGPoint(x: x, y: y), anchor: .leading)
            }
            let top = 200.0
            label("The character set", gap, top)
            var y = top + 36
            for line in Self.letters {
                ctx.draw(Text(line).font(face.font(150)).foregroundColor(Ink.ink1), at: CGPoint(x: gap, y: y), anchor: .topLeading)
                y += 172
            }
            y += 28
            for line in Self.marks {
                ctx.draw(Text(line).font(face.font(104)).foregroundColor(Ink.ink1), at: CGPoint(x: gap, y: y), anchor: .topLeading)
                y += 122
            }
            // The first two store frames, set in it.
            let fx = gap * 2 + Self.colW
            label("Store frames 1 and 2", fx, top)
            for k in 0..<2 {
                if let img = loadImage(dir.appending(path: "store-0\(k + 1)-\(face.rawValue).png").path) {
                    ctx.draw(Image(decorative: img, scale: 1).interpolation(.high),
                             in: CGRect(x: fx + Double(k) * (Self.fw + Self.fgap), y: top + 36, width: Self.fw, height: Self.fh))
                }
            }
            // The store's captions, at about the size a store frame sets them on a phone.
            let cy = max(y, top + 36 + Self.fh) + 90
            label("The store's captions", gap, cy)
            let half = (size.width - gap * 3) / 2
            for (i, c) in Self.captions.enumerated() {
                let x = gap + Double(i / 4) * (half + gap)
                ctx.draw(Text(c).font(face.font(64)).foregroundColor(Ink.ink1),
                         at: CGPoint(x: x, y: cy + 40 + Double(i % 4) * 92), anchor: .topLeading)
            }
        }
    }
}

@MainActor func renderFontSheets(_ which: String, out: URL) {
    if which == "face" || which == "face-sheet" {
        let dir = out.appending(path: "fonts")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for piece in [FontPiece.store01, .store02] {
            writePNG(piece.view(.starhop), points: piece.canvas, scale: 1, to: dir.appending(path: "\(piece.rawValue)-starhop.png"))
        }
        writePNG(FaceSheet(dir: dir), points: FaceSheet.size, scale: 1, to: out.appending(path: "face-sheet.png"))
    }
    if which == "fonts4" || which == "fonts4-store-01" {
        let dir = out.appending(path: "fonts")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for face in round4Faces {
            writePNG(FontPiece.store01.view(face), points: FontPiece.store01.canvas, scale: 1, to: dir.appending(path: "store-01-\(face.rawValue).png"))
        }
        writePNG(Round4Sheet(dir: dir), points: Round4Sheet.size(count: round4Faces.count), scale: 1, to: out.appending(path: "fonts4-store-01.png"))
    }
    if which == "fonts5" || which == "fonts5-store-01" {
        let dir = out.appending(path: "fonts")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for face in round5Faces {
            writePNG(FontPiece.store01.view(face), points: FontPiece.store01.canvas, scale: 1, to: dir.appending(path: "store-01-\(face.rawValue).png"))
        }
        let sheet = Round4Sheet(
            dir: dir, faces: round5Faces,
            title: "Store frame 1: Starhop's own face, round 5",
            subtitle: "A and D2 as they were, then D2 three ways. Each moves one thing, so the pick says which way to go.",
            letters: ["A", "D2", "E1", "E2", "E3"],
            notes: [nil, "Round 4, unchanged."],
            finish: (.r4Vega, .r5Base, "Under all three: D2 finished, its bowls meeting their stems smoothly and its t and j ending in real curves"))
        writePNG(sheet, points: Round4Sheet.size(count: round5Faces.count, finish: true), scale: 1, to: out.appending(path: "fonts5-store-01.png"))
    }
    if which == "fonts6" || which == "fonts6-store-01" {
        let dir = out.appending(path: "fonts")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for face in round6Faces {
            writePNG(FontPiece.store01.view(face), points: FontPiece.store01.canvas, scale: 1, to: dir.appending(path: "store-01-\(face.rawValue).png"))
        }
        let sheet = Round4Sheet(
            dir: dir, faces: round6Faces,
            title: "Store frame 1: Starhop's own face, round 6",
            subtitle: "A and round 5's three for reference, then the three in one, moved toward SF Pro by two distances.",
            letters: ["A", "E1", "E2", "E3", "F1", "F2"],
            finish: (.r5Sheared, .r6F2, "The one change to E1's shear: the e's and the c's lower ends now cut across the stroke, so both open"),
            finishWord: "select",
            finishCaptions: ("E1, round 5", "F2"))
        writePNG(sheet, points: Round4Sheet.size(count: round6Faces.count, finish: true), scale: 1, to: out.appending(path: "fonts6-store-01.png"))
    }
    let dir = out.appending(path: "fonts")
    for piece in FontPiece.allCases {
        let name = "fonts-" + piece.rawValue
        guard which == "all" || which == "fonts" || which == name else { continue }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for face in comparedFaces {
            writePNG(piece.view(face), points: piece.canvas, scale: 1, to: dir.appending(path: "\(piece.rawValue)-\(face.rawValue).png"))
        }
        writePNG(FontSheet(piece: piece, dir: dir), points: FontSheet.size(piece), scale: 1, to: out.appending(path: name + ".png"))
    }
    for piece in FontPiece.allCases {
        let name = "fonts2-" + piece.rawValue
        guard which == "fonts2" || which == name else { continue }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for face in blendFaces {
            writePNG(piece.view(face), points: piece.canvas, scale: 1, to: dir.appending(path: "\(piece.rawValue)-\(face.rawValue).png"))
        }
        writePNG(FontSheet(piece: piece, dir: dir, faces: blendFaces), points: FontSheet.size(piece, count: blendFaces.count), scale: 1,
                 to: out.appending(path: name + ".png"))
    }
    for piece in FontPiece.allCases {
        let name = "fonts3-" + piece.rawValue
        guard which == "fonts3" || which == name else { continue }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for face in ownFaces {
            writePNG(piece.view(face), points: piece.canvas, scale: 1, to: dir.appending(path: "\(piece.rawValue)-\(face.rawValue).png"))
        }
        writePNG(FontSheet(piece: piece, dir: dir, faces: ownFaces), points: FontSheet.size(piece, count: ownFaces.count), scale: 1,
                 to: out.appending(path: name + ".png"))
    }
}
