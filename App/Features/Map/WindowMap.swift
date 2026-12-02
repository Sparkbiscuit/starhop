import Observation
import StarhopCore

/// One window's Star Map: the tree's model and the sky's, kept by the window (`RootView`) rather than by
/// `MapScreen`. The window swaps its roots when it changes between compact and regular (an iPhone Duo
/// folded or opened out, an iPad split resized past the middle), and iPad and the Mac make the Map's screen
/// again each time its section comes back; with the models here, the map comes back as it was: the same
/// focus, zoom and camera in One Song, and the same selected star and camera in the sky, never a fresh Fit.
///
/// The models take the window's sizes (`MapDevice`) from whichever `MapScreen` shows them
/// (`MapModel.setDevice`, `NetworkModel.device`), so the first look is laid out for the window it's in.
@Observable @MainActor
final class WindowMap {
    let tree = MapModel(device: .window(regularWidth: true))
    let sky = NetworkModel(device: .window(regularWidth: true))

    /// - Parameter isSample: the sample sky's map (App/Sample/SampleSky.swift): the stars dragged in Links are kept
    ///   only in memory and go with the sample, never among the person's own pins.
    init(isSample: Bool = false) {
        if isSample { sky.keepsPins = false }
    }
}
