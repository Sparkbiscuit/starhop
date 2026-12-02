import StarhopCore
import SwiftUI

/// Prepares a private sky for an image. The banner keeps its original animated camera and the card
/// uses a still camera with its own framing and full-strength fields.
@MainActor
enum StarMapSnapshot {
    static func model(
        library: LibraryModel, device: MapDevice, viewport: MapViewport, scale: Double,
        arrangement: NetworkArrangement = .constellations, still: Bool = false
    ) -> NetworkModel {
        let model = NetworkModel(device: device, isStill: still)
        model.displayScale = scale
        let titles = Dictionary(library.songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
        model.setLibrary(
            songs: library.songs, transitions: library.transitions, titles: titles, graph: library.graph,
            aliases: library.aliases
        )
        model.setShow(.all)
        model.setArrangement(arrangement, animated: false)
        model.viewport = viewport
        return model
    }

    /// A sky of only `songs` and `transitions`, every star at its place in `places` (layout points), in
    /// Constellations: the shared sheet's, from a share link (docs/design/share-links.md).
    static func model(
        songs: [Song], transitions: [StarhopCore.Transition], places: [String: MapPoint], viewport: MapViewport, scale: Double
    ) -> NetworkModel {
        let model = NetworkModel(device: .pad, isStill: true)
        model.displayScale = scale
        model.setStillPlaces(places)
        let titles = Dictionary(songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
        model.setLibrary(songs: songs, transitions: transitions, titles: titles, graph: TransitionGraph(transitions))
        model.setShow(.all)
        model.setArrangement(.constellations, animated: false)
        model.viewport = viewport
        return model
    }

    /// Both the first layout and the clouds can be computed off the main actor on large libraries.
    /// The banner gives up after 5 s. A card waits longer (`seconds`): it renders ahead, off the tap, and a big
    /// library's first layout can take that long, which would leave Share off for good.
    static func place(_ model: NetworkModel, seconds: Int = 5) async -> Bool {
        model.enter()
        model.appeared()
        model.viewportChanged()
        for _ in 0..<(seconds * 20) where !model.isPlaced {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return false }
        }
        return model.isPlaced && !Task.isCancelled
    }

    static func light(_ ids: [String], on model: NetworkModel) async {
        model.setRoute(ids)
        // The banner lets the hops draw on and its camera come to rest.
        try? await Task.sleep(for: .seconds(4))
    }
}
