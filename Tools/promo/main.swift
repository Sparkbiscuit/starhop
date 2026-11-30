// Tools/promo/run.sh <piece|all> [outdir]: renders the promo pieces (kit.swift, and one file per family).
import Foundation
import SwiftUI

let args = CommandLine.arguments
let which = args.count > 1 ? args[1] : "all"
let out = URL(fileURLWithPath: args.count > 2 ? args[2] : "build/promo", isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

@MainActor
func render(_ name: String, _ make: () -> Void) {
    if which == "all" || which == name || name.hasPrefix(which + "-") { make() }
}

MainActor.assumeIsolated {
    render("iap-yearly") { writePNG(YearlyArt(), points: CGSize(width: 1024, height: 1024), scale: 1, to: out.appending(path: "iap-yearly.png")) }
    render("iap-yearly-ring") { writePNG(YearlyRingArt(), points: CGSize(width: 1024, height: 1024), scale: 1, to: out.appending(path: "iap-yearly-ring.png")) }
    render("iap-yearly-sheet") { writePNG(YearlySheet(dir: out), points: CGSize(width: 2 * 520 + 3 * 48, height: 1000), scale: 1, to: out.appending(path: "iap-yearly-sheet.png")) }
    render("iap-lifetime") { writePNG(LifetimeArt(), points: CGSize(width: 1024, height: 1024), scale: 1, to: out.appending(path: "iap-lifetime.png")) }
    render("iap-monthly") { writePNG(MonthlyArt(), points: CGSize(width: 1024, height: 1024), scale: 1, to: out.appending(path: "iap-monthly.png")) }
    render("retention-3840") { writePNG(RetentionArt(), points: CGSize(width: 1920, height: 1080), scale: 2, to: out.appending(path: "retention-3840.png")) }
    for (i, shot) in storeShots.enumerated() {
        let name = "store-" + (shot.raw as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: "")
        render(name) { writePNG(StoreFrame(index: i, shot: shot), points: CGSize(width: 1206, height: 2622), scale: 1, to: out.appending(path: name + ".png")) }
    }
    // The title-font probe: frame 2 (it has the Pro tag) in every face, for the art director's own comparison.
    for face in CaptionFace.allCases {
        render("fontprobe-" + face.rawValue) {
            try? FileManager.default.createDirectory(at: out.appending(path: "fontprobe"), withIntermediateDirectories: true)
            writePNG(StoreFrame(index: 1, shot: storeShots[1], face: face), points: CGSize(width: 1206, height: 2622), scale: 1, to: out.appending(path: "fontprobe/\(face.rawValue).png"))
        }
    }
    renderFontSheets(which, out: out)
    renderLookdevSheet(which, out: out)
    renderIconLayers(which, root: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
    renderHeaders(which, out: out)
    renderPreviewSky(which, out: out)
    render("site-sky-wide") { writePNG(SiteHero(preview: false), points: CGSize(width: 2400, height: 1250), scale: 1, to: out.appending(path: "site-sky-wide.png")) }
    render("site-hero-preview") { writePNG(SiteHero(preview: true), points: CGSize(width: 2400, height: 1250), scale: 1, to: out.appending(path: "site-hero-preview.png")) }
    render("social-still") { writePNG(SocialPost(tall: false), points: CGSize(width: 1080, height: 1350), scale: 1, to: out.appending(path: "social-still.png")) }
    render("social-cover") { writePNG(SocialPost(tall: true), points: CGSize(width: 1080, height: 1920), scale: 1, to: out.appending(path: "social-cover.png")) }
    for look in Look.allCases {
        render("look-" + look.rawValue) { writePNG(LookFrame(look: look), points: CGSize(width: 1920, height: 1080), scale: 1, to: out.appending(path: "look-\(look.rawValue).png")) }
    }
    render("look-board") { writePNG(LookBoard(dir: out), points: CGSize(width: 1920, height: 1260), scale: 1, to: out.appending(path: "look-board.png")) }
    let shots = ProcessInfo.processInfo.environment["PROMO_SHOTS"] ?? "shots"
    let mockSources: [AppMock: String] = [
        .map: "\(rawRoot)/phone/01-sky.png", .path: "\(rawRoot)/phone/02-route.png",
        .plans: "\(shots)/onboarding-plans/phone-mac/phone-plans-upgrade.png", .mixed: "\(shots)/booth-fixes/phone-booth-2-mixed.png",
    ]
    for mock in AppMock.allCases {
        render("mock-" + mock.rawValue) { writePNG(AppMockView(mock: mock, path: mockSources[mock]!), points: CGSize(width: 1206, height: 2622), scale: 1, to: out.appending(path: "mock-\(mock.rawValue).png")) }
    }
    render("storyboard-sheet") { writeStoryboard(to: out.appending(path: "storyboard-sheet.pdf")) }
    for b in previewBeats {
        render("preview-bar" + b.bar) { writePNG(PreviewFrame(beat: b), points: CGSize(width: 886, height: 1920), scale: 1, to: out.appending(path: "preview-bar\(b.bar).png")) }
    }
    render("preview-board") { writePNG(PreviewBoard(dir: out), points: CGSize(width: 3000, height: 1260), scale: 1, to: out.appending(path: "preview-board.png")) }
    render("retention-5244") { writePNG(RetentionArt(), points: CGSize(width: 2622, height: 1475), scale: 2, to: out.appending(path: "retention-5244.png")) }
}
