import StarhopCore
import SwiftUI

/// The shared sheet's sky (docs/design/share-links.md, In the app): the shared stars at the places the sender's
/// card gave them, drawn by the share card's own still renderer (`StarMapSnapshot`) on a small night of their
/// own: key-coloured stars, the links lit as a path in their keys' colours, the lane at three times the Star
/// Map's strength, no names. The stars are framed into the sky as the card frames its band (30 pt at the
/// sides, 24 pt top and bottom), and the sky fades into the night over its last 24 pt. Drawn once to an image
/// for the sheet's width, so nothing in the sheet moves the live Star Map.
struct SharedSky: View {
    let selection: SharedSelection
    let height: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var width: CGFloat = 0
    @State private var rendered: Rendered?

    private struct Rendered {
        let width: CGFloat
        let image: CGImage
    }

    var body: some View {
        Color.nightNavy
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .topLeading) {
                if let rendered, abs(rendered.width - width) < 1 {
                    Image(decorative: rendered.image, scale: displayScale)
                        .mask(fade)
                        .transition(.opacity)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .task(id: width) {
                guard width > 0 else { return }
                let size = CGSize(width: width, height: height)
                guard let image = await SharedSkyRenderer.render(selection, size: size, scale: displayScale),
                      !Task.isCancelled else { return }
                withAnimation(Motion.standard.current) { rendered = Rendered(width: size.width, image: image) }
            }
            .accessibilityHidden(true)
    }

    /// Full strength down to 24 pt from the foot, then into the night.
    private var fade: some View {
        LinearGradient(stops: [
            .init(color: .white, location: 0),
            .init(color: .white, location: max(0, (height - 24) / height)),
            .init(color: .clear, location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// Draws a shared selection's sky to an image, as `ShareCardImage.render` draws the card's.
@MainActor
enum SharedSkyRenderer {
    static func render(_ selection: SharedSelection, size: CGSize, scale: CGFloat) async -> CGImage? {
        guard !selection.songs.isEmpty, size.width >= 1, size.height >= 1 else { return nil }
        let ids = selection.songs.indices.map { "shared:\($0)" }
        let date = Date(timeIntervalSinceReferenceDate: 0)
        // Each star where the card put it, in a band as wide as this sky and as tall as the card's band was for its
        // width (`r`), so the shape keeps its proportions. The Star Map's clouds and lane are sized for its own
        // hops (about 110 pt at zoom 1), so the stars are spread that far apart in layout points; the camera then
        // frames them into the sky, at most 1.2 times the Star Map's usual zoom.
        let bandHeight = size.width * selection.bandAspect
        let points = selection.places.map { CGPoint(x: $0.x * size.width, y: $0.y * bandHeight) }
        let hops = selection.links
            .map { hypot(points[$0.from].x - points[$0.to].x, points[$0.from].y - points[$0.to].y) }
            .filter { $0 > 1 }
            .sorted()
        let unit = hops.isEmpty ? 1 : NetworkSimulation.linkDistance / hops[hops.count / 2]
        var places: [String: MapPoint] = [:]
        for (index, id) in ids.enumerated() {
            places[id] = MapPoint(x: points[index].x * unit, y: points[index].y * unit)
        }
        let songs = selection.songs.enumerated().map { index, song in
            Song(id: ids[index], title: song.title, artist: song.artist, bpmOverride: song.bpm, keyOverride: song.musicalKey, addedAt: date)
        }
        // The links as tried transitions, so they draw whole under the lit path.
        let transitions = selection.links.map {
            StarhopCore.Transition(from: ids[$0.from], to: ids[$0.to], status: .tested, createdAt: date)
        }
        let model = StarMapSnapshot.model(
            songs: songs, transitions: transitions, places: places, viewport: MapViewport(size: size), scale: scale
        )
        guard await StarMapSnapshot.place(model, seconds: 10) else { return nil }
        let skyScale = model.setStillRoute(ids, in: CGRect(origin: .zero, size: size), showNames: false, zoomsOutFreely: true)
        await model.prepareStillNebulae()
        guard !Task.isCancelled else { return nil }
        let view = SharedSkyPicture(model: model, size: size, skyScale: skyScale, scale: scale)
            .environment(\.colorScheme, .dark)
            .environment(\.layoutDirection, .leftToRight)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(size)
        renderer.isOpaque = true
        return renderer.cgImage
    }
}

/// The card's layers, back to front, without its type or names: the night, the sky, the clouds and lane, the chart.
private struct SharedSkyPicture: View {
    let model: NetworkModel
    let size: CGSize
    let skyScale: CGFloat
    let scale: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.nightNavy
                .overlay(alignment: .topLeading) {
                    StarMapSky(model: model)
                        .environment(\.displayScale, scale * skyScale)
                        .scaleEffect(skyScale, anchor: .topLeading)
                }
            StarMapChart(model: model, layer: .atmosphere, outputScale: skyScale)
            StarMapChart(model: model, layer: .chart, outputScale: skyScale)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}
