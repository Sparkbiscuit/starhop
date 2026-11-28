#if DEBUG
import ImageIO
import StarhopCore
import SwiftUI
import UniformTypeIdentifiers

/// The sky banner (Debug builds only; docs/marketing/store/visual-system.md, The sky banner): the demo library's Star
/// Map drawn by the app's own renderer, with no chrome, written as a PNG, and the app quits. It is the picture behind
/// the App Store's Header and Search Results assets, the site's hero and the Open Graph card.
///
/// `-StarhopSkyBanner <png path, or a file name in the app's tmp folder>` turns it on, with:
/// - `-StarhopSkyBannerSize <W>x<H>`: the picture's pixels (default 5244x2950).
/// - `-StarhopSkyBannerView links|keys`: Constellations (Links) or the Wheel (Keys). Default links.
/// - `-StarhopSkyBannerScale <n>`: pixels per point, so how big the stars and the type draw against the picture
///   (default: the picture's width over 1500 points, as if a 1500pt window were scaled up).
/// - `-StarhopSkyBannerInsets <top>,<leading>,<bottom>,<trailing>`: fractions of the picture the chart keeps
///   clear, so Fit puts the chart in the rest (default 0.05,0.15,0.30,0.15: the middle 70% of the width, the top
///   65%, which leaves the bottom 30% for the store's name and icon).
/// - `-StarhopSkyBannerRoute "<title>|<title>|..."` lights a route; `-StarhopSkyBannerSelect <title>` puts one
///   star's nameplate up (and `-StarhopSkyBannerPan "<dx>,<dy>"` moves the chart, as fractions of the picture, to
///   give it room). Without them the sky is plain.
///
/// It runs through the demo store (`-StarhopDemoStore YES`), after the library is in, and uses `ImageRenderer`, so
/// no window is needed.
@MainActor
enum SkyBanner {
    static var isRequested: Bool { DebugFlags.string("StarhopSkyBanner") != nil }

    static func run(app: AppModel, library: LibraryModel, player: PreviewPlayer) async {
        guard let output = DebugFlags.string("StarhopSkyBanner") else { return }
        defer { exit(0) }
        let pixels = DebugFlags.size("StarhopSkyBannerSize") ?? CGSize(width: 5244, height: 2950)
        let scale = DebugFlags.double("StarhopSkyBannerScale") ?? Double(pixels.width) / 1500
        let logical = CGSize(width: pixels.width / scale, height: pixels.height / scale)
        let wheel = DebugFlags.string("StarhopSkyBannerView")?.lowercased() == "keys"
        let insets = (DebugFlags.string("StarhopSkyBannerInsets") ?? "0.05,0.15,0.30,0.15")
            .split(separator: ",").compactMap { Double($0) }
        let fractions = insets.count == 4 ? insets : [0.05, 0.15, 0.30, 0.15]

        let model = NetworkModel(device: .window(regularWidth: true))
        model.displayScale = scale
        model.reduceMotion = false
        let titles = Dictionary(library.songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
        model.setLibrary(
            songs: library.songs, transitions: library.transitions, titles: titles, graph: library.graph,
            aliases: library.aliases
        )
        model.setShow(.all)
        model.setArrangement(wheel ? .wheel : .constellations, animated: false)
        model.viewport = MapViewport(
            size: logical,
            insets: EdgeInsets(
                top: logical.height * fractions[0], leading: logical.width * fractions[1],
                bottom: logical.height * fractions[2], trailing: logical.width * fractions[3]
            )
        )
        model.enter()
        model.appeared()
        model.viewportChanged()
        for _ in 0..<100 where !model.isPlaced { try? await Task.sleep(for: .milliseconds(50)) }
        guard model.isPlaced else {
            NSLog("StarhopSkyBanner: the sky never placed")
            return
        }
        if let text = DebugFlags.string("StarhopSkyBannerRoute") {
            model.setRoute(text.split(separator: "|").compactMap { model.songID(matching: String($0)) })
            // The route draws on hop by hop, and the camera frames it.
            try? await Task.sleep(for: .seconds(4))
        }
        // `-StarhopSkyBannerPan "<dx>,<dy>"`: the chart moves that far (fractions of the picture), so a nameplate has
        // room under it instead of over the chart's last labels.
        if let pan = DebugFlags.string("StarhopSkyBannerPan")?.split(separator: ",").compactMap({ Double($0) }), pan.count == 2 {
            model.pan(by: CGSize(width: pan[0] * logical.width, height: pan[1] * logical.height))
            try? await Task.sleep(for: .milliseconds(500))
        }
        if let title = DebugFlags.string("StarhopSkyBannerSelect"), let id = model.songID(matching: title) {
            model.select(id)
            // The nameplate's cover loads asynchronously, and a renderer with no window never asks; load it first so
            // it's in `ArtworkLoader`'s cache when the nameplate is drawn.
            if let text = library.song(id)?.artworkURL, let url = URL(string: text) {
                _ = await ArtworkLoader.shared.image(for: url)
            }
        }
        // Let the glows and the camera settle.
        try? await Task.sleep(for: .seconds(2))

        let view = SkyBannerView(model: model, size: logical)
            .environment(library)
            .environment(app)
            .environment(player)
            .environment(\.displayScale, scale)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(logical)
        guard let image = renderer.cgImage else {
            NSLog("StarhopSkyBanner: nothing rendered")
            return
        }
        let url = output.hasPrefix("/")
            ? URL(fileURLWithPath: output)
            : FileManager.default.temporaryDirectory.appending(path: output, directoryHint: .notDirectory)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        if CGImageDestinationFinalize(destination) {
            NSLog("StarhopSkyBanner: wrote %@ (%dx%d)", url.path, image.width, image.height)
        }
    }
}

/// The sky with no chrome: the field, the vignette, the chart, and a nameplate if a star is selected.
private struct SkyBannerView: View {
    let model: NetworkModel
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.nightNavy
            StarMapSky(model: model)
            let half = hypot(size.width, size.height) / 2
            RadialGradient(
                stops: [.init(color: .clear, location: 0.55), .init(color: Color.nightNavy.opacity(0.35), location: 1)],
                center: .center, startRadius: 0, endRadius: max(half, 1)
            )
            StarMapChart(model: model)
            StarNameplateLayer(model: model)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}
#endif
