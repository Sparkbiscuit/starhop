import Observation
import StarhopCore
import StarhopStore
import SwiftUI

/// Onboarding's four pages (docs/design/onboarding.md, The pages).
enum OnboardingPage: Int, CaseIterable, Comparable, Sendable {
    case map = 1
    case path
    case keys
    case bring

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var next: OnboardingPage? { OnboardingPage(rawValue: rawValue + 1) }
    var previous: OnboardingPage? { OnboardingPage(rawValue: rawValue - 1) }
}

/// The sample the sky draws: the store's demo library cut to 18 songs (Tools/storeshots/demo/make_demo.py),
/// bundled as App/Resources/Onboarding/sample.segue.json. Fictional songs with no artwork, preview URLs or
/// Apple IDs, so nothing loads, plays or matches.
///
/// They never reach the DJ's library: the sample is restored into a database of its own, in memory, and its
/// `LibraryModel` is handed only to the sky. The analyzer, the Apple Music backfill, Spotlight, the Try Next
/// widget and search all hold the app's library (StarhopApp), so none of them ever sees these songs.
@MainActor
enum OnboardingSample {
    /// Page 2's route, from Now to Request.
    static let route = ["demo:tidewater", "demo:paper-lanterns", "demo:night-ferry", "demo:ferris-wheel", "demo:satellite-hearts"]
    /// Page 1's selected star.
    static let selected = "demo:tidewater"
    /// Page 3's nameplates, spread round the wheel.
    static let featured = ["demo:glasshouse", "demo:satellite-hearts", "demo:kopf-hoch-kiez"]

    static var url: URL? {
        Bundle.main.url(forResource: "sample.segue", withExtension: "json")
            ?? Bundle.main.url(forResource: "sample.segue", withExtension: "json", subdirectory: "Onboarding")
    }

    /// The sample restored into an in-memory database of its own. Nil if the file is missing or doesn't read.
    static func makeDatabase() -> StarhopDatabase? {
        guard let url, let database = try? StarhopDatabase.inMemory() else { return nil }
        do {
            try database.importer.importFile(at: url)
        } catch {
            return nil
        }
        return database
    }
}

/// The sky behind all four pages: `StarMapCanvas` on a `NetworkModel` of its own, over the sample's library,
/// with an `AppModel`, `PreviewPlayer` (which plays nothing) and `LibraryActions` of its own, so the canvas's
/// selection and menus never touch the window's. It's made once and never reloads; each page moves it.
@Observable @MainActor
final class OnboardingSkyModel {
    let library: LibraryModel
    let network = NetworkModel(device: .phone)
    let app = AppModel()
    let player = PreviewPlayer(fullSongs: nil)
    let actions: LibraryActions

    /// The page the sky shows.
    private(set) var page: OnboardingPage
    /// The sky has placed its stars and taken its first page's state.
    private(set) var isReady = false
    /// Page 4's fade: the stars fall to 25% behind the choices.
    var isFaded: Bool { page == .bring }

    /// Opens at its page's settled state rather than playing the first page's arrival (a debug flag, a shot).
    @ObservationIgnored private let opensSettled: Bool
    @ObservationIgnored private var step: Task<Void, Never>?
    @ObservationIgnored private var hasEntered = false
    @ObservationIgnored private var viewport = MapViewport()
    /// The room each page keeps at the top and bottom of a narrow sky for its nameplates, so none covers a
    /// label (the sample's stars fill a phone's sky).
    @ObservationIgnored private var reserve = EdgeInsets()

    init(page: OnboardingPage, opensSettled: Bool) {
        let database = OnboardingSample.makeDatabase()
        library = LibraryModel(database: database)
        actions = LibraryActions(library: library)
        self.page = page
        self.opensSettled = opensSettled || page != .map
        // Eighteen songs at a library's 1.5 left the sample small in its part of the window (the Mac's 440pt,
        // the iPad's 58%): it fills it, as far as the pinch would go.
        network.fitMaximumZoom = NetworkCamera.zoomRange.upperBound
    }

    isolated deinit {
        step?.cancel()
    }

    /// The library changed (the sample arriving, once): the sky takes it.
    func libraryChanged() {
        let titles = Dictionary(library.songs.map { ($0.id, $0.display.title) }, uniquingKeysWith: { first, _ in first })
        network.setLibrary(songs: library.songs, transitions: library.transitions, titles: titles, graph: library.graph)
        enterIfReady()
    }

    /// The sky's size, and the edges covered by bars and buttons that the camera frames inside of.
    func viewportChanged(size: CGSize, insets: EdgeInsets, regularWidth: Bool) {
        baseInsets = insets
        let next = MapViewport(size: size, insets: reserved(insets, size: size))
        guard next != viewport || network.device != MapDevice.window(regularWidth: regularWidth) else { return }
        viewport = next
        network.device = MapDevice.window(regularWidth: regularWidth)
        network.viewControlHeight = 0
        network.viewport = next
        if hasEntered {
            network.viewportChanged()
            // Page 4's camera stays eased out after a resize.
            if page == .bring, !Motion.systemReduceMotion { network.zoom(by: Self.easeOut) }
        } else {
            enterIfReady()
        }
    }

    @ObservationIgnored private var baseInsets = EdgeInsets()

    /// The insets plus what this page keeps for its nameplates (narrow skies only).
    private func reserved(_ insets: EdgeInsets, size: CGSize) -> EdgeInsets {
        var out = insets
        reserve = EdgeInsets()
        if size.width < 500, size.height < 640 {
            switch page {
            case .keys: reserve.top = 40; reserve.bottom = 40
            case .map, .path, .bring: break
            }
        }
        out.top += reserve.top
        out.bottom += reserve.bottom
        network.showcaseReserve = reserve
        return out
    }

    /// The page turned: the camera frames inside its own reserve.
    private func applyReserve() {
        let next = MapViewport(size: viewport.size, insets: reserved(baseInsets, size: viewport.size))
        guard next != viewport else { return }
        viewport = next
        network.viewport = next
        if hasEntered { network.viewportChanged() }
    }

    /// The sky opens once it has its songs and its size: on Links for the first two pages, on Keys after.
    private func enterIfReady() {
        guard !hasEntered, !library.songs.isEmpty, !viewport.isEmpty else { return }
        hasEntered = true
        network.setShow(.all)
        network.setArrangement(page >= .keys ? .wheel : .constellations, animated: false)
        network.enter()
        run { [weak self] in
            guard let self else { return }
            guard await self.waitUntilPlaced() else { return }
            self.isReady = true
            if self.opensSettled {
                await self.settle(on: self.page, from: nil)
            } else {
                // Page 1's arrival: the stars, then the lines, then Tidewater at 1.4s.
                self.network.playIntro()
                try? await Task.sleep(for: .seconds(1.4))
                guard !Task.isCancelled else { return }
                self.network.select(OnboardingSample.selected)
                self.network.plated = [OnboardingSample.selected]
                self.network.relabel(immediately: true)
            }
        }
    }

    /// The page turned: the sky moves to its state, playing each step (in reverse going back).
    func go(to newPage: OnboardingPage) {
        guard newPage != page else { return }
        let old = page
        page = newPage
        guard isReady else { return }
        run { [weak self] in
            await self?.settle(on: newPage, from: old)
        }
    }

    /// Moves the sky to `page`'s state from `old`'s (nil: from nothing, at once).
    private func settle(on page: OnboardingPage, from old: OnboardingPage?) async {
        network.finishIntro()
        applyReserve()
        let animated = old != nil
        switch page {
        case .map:
            network.featured = []
            network.setRoute(nil)
            if network.arrangement != .constellations {
                network.setArrangement(.constellations, animated: animated)
                guard await waitUntilStill() else { return }
            }
            network.fit(animated: animated)
            network.select(OnboardingSample.selected)
            network.plated = [OnboardingSample.selected]
            network.relabel(immediately: true)
        case .path:
            network.plated = []
            network.featured = []
            network.select(nil)
            if network.arrangement != .constellations {
                // Back from Keys: the morph to Links plays first, then the route draws again.
                network.setArrangement(.constellations, animated: animated)
                guard await waitUntilStill() else { return }
            }
            network.setRoute(OnboardingSample.route)
        case .keys:
            network.select(nil)
            network.setRoute(nil)
            if old == .bring {
                network.fit(animated: true)
            } else if network.arrangement != .wheel {
                network.setArrangement(.wheel, animated: animated)
            } else {
                network.fit(animated: animated)
            }
            guard await waitUntilStill() else { return }
            network.plated = OnboardingSample.featured
            network.relabel(immediately: true)
            network.featured = OnboardingSample.featured
        case .bring:
            network.plated = []
            network.featured = []
            network.select(nil)
            network.setRoute(nil)
            if old == nil || old == .map || old == .path, network.arrangement == .constellations {
                // Skip from the first pages: the sky leaves as it is, Links.
                network.fit(animated: false)
            }
            if !Motion.systemReduceMotion {
                // The sample leaves room: the camera eases out 15% as the stars fade.
                if !animated { _ = await waitUntilStill() }
                network.zoom(by: Self.easeOut)
            }
        }
    }

    /// Page 4's camera: 15% further out.
    private static let easeOut = 0.85

    private func run(_ work: @escaping @MainActor () async -> Void) {
        step?.cancel()
        step = Task { await work() }
    }

    /// Waits for the sky to place its stars (it lays them out off the main actor), for up to five seconds.
    private func waitUntilPlaced() async -> Bool {
        for _ in 0..<100 where !network.isPlaced {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return false }
        }
        return network.isPlaced && !Task.isCancelled
    }

    /// Waits for the morph, the camera and the route to come to rest, for up to three seconds.
    private func waitUntilStill() async -> Bool {
        try? await Task.sleep(for: .milliseconds(50))
        for _ in 0..<60 where network.isMoving {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return false }
        }
        return !Task.isCancelled
    }
}

/// The sky as a view: the canvas, the route's two labels on page 2, and page 4's fade. It takes no touches,
/// and VoiceOver reads it as one element with a line per page.
struct OnboardingSky: View {
    let sky: OnboardingSkyModel
    /// The edges the camera frames inside of: the status bar and Skip over a stacked sky.
    var insets = EdgeInsets()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                if sky.network.isPlaced, sky.network.layout != nil {
                    StarMapCanvas(model: sky.network, onShowInTree: { _ in })
                }
                if sky.page == .path {
                    OnboardingRouteLabels(network: sky.network)
                        .transition(.opacity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            // The canvas's own stars and nameplates aren't stops: the sky is one element (below).
            .accessibilityHidden(true)
            .opacity(sky.isFaded ? 0.25 : 1)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.6), value: sky.isFaded)
            .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: sky.page)
            .onChange(of: proxy.size, initial: true) { _, size in
                sky.viewportChanged(size: size, insets: insets, regularWidth: size.width >= 500)
            }
            .onChange(of: insets) { _, insets in
                sky.viewportChanged(size: proxy.size, insets: insets, regularWidth: proxy.size.width >= 500)
            }
        }
        .onChange(of: sky.library.revision, initial: true) {
            sky.libraryChanged()
        }
        .environment(sky.library)
        .environment(sky.app)
        .environment(sky.player)
        .environment(sky.actions)
        .environment(\.starMapShowcase, true)
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("onboarding.sky")
    }

    private var spoken: LocalizedStringResource {
        switch sky.page {
        case .map: .onboardingSkyMap
        case .path: .onboardingSkyPath
        case .keys, .bring: .onboardingSkyKeys
        }
    }
}

/// Page 2's labels over the route's end stars: Now over Tidewater, Request over Satellite Hearts. They follow
/// the stars as the camera frames the route, and show once the route has drawn to them.
private struct OnboardingRouteLabels: View {
    let network: NetworkModel

    var body: some View {
        let _ = network.frame
        let route = network.route
        ZStack(alignment: .topLeading) {
            if route.count > 1, let first = route.first, let last = route.last {
                if let point = network.screenPoint(of: first) {
                    label(Text(.onboardingLabelNow), color: Color.ink1)
                        .position(x: point.x, y: point.y - 24)
                }
                if network.routeProgress >= Double(route.count - 1) - 0.01, let point = network.screenPoint(of: last) {
                    label(Text(.onboardingLabelRequest), color: Color.goldText)
                        .position(x: point.x, y: point.y - 24)
                        .transition(.opacity)
                }
            }
        }
        .frame(width: network.viewport.size.width, height: network.viewport.size.height, alignment: .topLeading)
    }

    private func label(_ text: Text, color: Color) -> some View {
        text
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.surface3, in: Capsule())
    }
}
