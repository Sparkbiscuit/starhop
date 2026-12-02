import Observation
import os
import QuartzCore
import StarhopCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// What the Star Map draws for a song.
struct StarSong: Equatable, Sendable {
    let title: String
    let artists: String
    let key: MusicalKey?
    let bpm: Double?
}

/// A star's look, worked out once per chart: its magnitude and its key's colours.
struct StarLook: Sendable {
    let id: String
    let links: Int
    let magnitude: StarMagnitude
    let key: MusicalKey?
    let camelot: CamelotKey?
    /// The key's base colour (blooms, rims, lines), or `ink3` with no key yet (docs/design/usability-1.md, 2).
    let base: Color
    /// The key's colour on dark (the core's middle), or `ink3`.
    let glow: Color
}

/// A line's look: its ends, colours, keys and style.
struct LineLook: Sendable {
    enum Style {
        /// Tested or played.
        case solid
        /// An idea or heard.
        case dashed
        /// A mashup: no arrival dot.
        case dotted
    }

    let id: String
    let from: Int
    let to: Int
    let fromColor: Color
    let toColor: Color
    let fromKey: CamelotKey?
    let toKey: CamelotKey?
    let rating: Int
    let style: Style

    /// docs/design/star-map.md, Lines: 0.8pt at no stars to 2.8 at five, in screen points.
    var width: Double { 0.8 + 0.4 * Double(rating) }
    /// 30% at no stars to 70% at five.
    var restOpacity: Double { 0.30 + 0.08 * Double(rating) }
}

/// Where a placed label sits on screen, from its star's centre.
struct LabelSpot: Equatable, Sendable {
    /// The label rect's origin, from the star's centre.
    var offset: CGPoint
    var size: CGSize
    var alignment: NetworkLabels.Alignment
    /// A grown name as it's set, broken onto two lines where it needs them (docs/design/map-larger-text.md);
    /// nil at the default size, where the title is drawn on one line as always.
    var text: String? = nil
    /// The name's type against the names' size: 1, or 85% on a card for a word wider than its line (`LabelText`).
    var fontScale: CGFloat = 1
}

/// A star's name as the map sets it: its size on screen, and its lines when it's grown past the default size.
struct LabelText: Equatable {
    let size: CGSize
    /// The title broken onto two lines (joined by a newline), or whole; nil at the default size. On a card's still sky,
    /// up to three lines, or as many as it takes on the pair card (`NetworkLabels.cardLines`).
    let text: String?
    /// More than one line.
    let isTwoLines: Bool
    /// The type against the names' size: 1, or `NetworkLabels.cardWordScale` on a card where a word is wider than its
    /// line.
    var fontScale: CGFloat = 1
    /// How many lines it takes.
    var lineCount = 1
}

/// The camera: the zoom and the layout point (zoom 1) in the middle of the visible area.
struct StarMapCamera: Equatable {
    var zoom: Double
    var center: MapPoint
}

/// One star for VoiceOver and Voice Control: where it is on screen when the map last came to rest.
struct AccessibleStar: Identifiable, Equatable {
    let id: String
    let point: CGPoint
    /// The 44pt target round the star and its drawn label, so the label's text belongs to the element.
    let frame: CGRect
    let links: Int
    let rank: Int
}

/// Drawn text on the Wheel for VoiceOver (and the accessibility audit): a key's code, or the hub's readout.
struct AccessibleText: Identifiable, Equatable {
    let id: String
    let label: String
    let frame: CGRect
}

/// One window's Star Map (docs/design/star-map.md): the chart in both arrangements (Constellations, from
/// `NetworkLayout`, and the Wheel, from `WheelLayout`), the camera, what's selected, hovered, pressed and
/// dragged, and the motion between them.
///
/// It draws through one `Canvas` the size of the screen, so the camera is its own: a zoom and a centre,
/// moved by pan, pinch, the scroll wheel, Fit and the morph. Everything that moves runs off one display
/// link (`StarMapClock`), stepped here a frame at a time: the camera's springs and the pan's momentum, the
/// forces round a dragged star, the morph between the arrangements, the pluck back to the wheel, and the
/// fades of selection and hover. When nothing moves the link pauses, so nothing moves at rest.
///
/// Positions and the per-star effects live in plain arrays the drawing reads, outside observation; `frame`
/// counts the steps so the canvas redraws once per frame.
@Observable @MainActor
final class NetworkModel {
    // MARK: Inputs, set by the screen

    /// The window's sizes, from the screen showing it: the iPhone's in a compact window, the iPad's in a
    /// regular one. The next visible area (`viewportChanged`) lays the sky out for them.
    var device: MapDevice
    var viewport = MapViewport()
    var accessibilitySize = false
    /// Show in Tree, from the canvas: a double tap on a star, the nameplate, Return.
    @ObservationIgnored var onShowInTree: ((String) -> Void)?
    /// Reduce Motion and Increase Contrast, from the canvas's environment.
    @ObservationIgnored var reduceMotion = false
    /// A card has a fixed camera and never participates in the window's animations or persisted pins.
    private let isStill: Bool
    var highContrast = false {
        didSet { if highContrast != oldValue { updateEmphasis() } }
    }

    // MARK: The chart

    /// Every song by default, so the sky's count is the Library's (docs/design/usability-1.md, 2).
    private(set) var show: NetworkShow = .all
    private(set) var arrangement: NetworkArrangement = .wheel
    /// Constellations as drawn: turned for a tall canvas. Nil until it's computed.
    private(set) var layout: NetworkLayout?
    private(set) var isPlaced = false
    /// The library's transitions by ID, as they are now.
    private(set) var transitions: [String: StarhopCore.Transition] = [:]
    /// What each song shows, by ID.
    @ObservationIgnored private(set) var songs: [String: StarSong] = [:]
    @ObservationIgnored private(set) var titles: [String: String] = [:]
    @ObservationIgnored private(set) var graph = TransitionGraph([])
    /// The Wheel for this chart and screen.
    @ObservationIgnored private(set) var wheel: WheelLayout?
    @ObservationIgnored private(set) var looks: [StarLook] = []
    @ObservationIgnored private(set) var lines: [LineLook] = []
    @ObservationIgnored private var indexByID: [String: Int] = [:]
    /// Each star's lines, by line index.
    @ObservationIgnored private var linesOfStar: [[Int]] = []

    // MARK: Drawn state (outside observation; `frame` says when it changed)

    /// Bumped every step that changed what's drawn.
    private(set) var frame = 0
    /// Where each star is drawn now, in layout points.
    @ObservationIgnored private(set) var positions: [MapPoint] = []
    /// Each star's place in Constellations (turned for the canvas) and on the Wheel.
    @ObservationIgnored private var constellation: [MapPoint] = []
    @ObservationIgnored private var wheelTargets: [MapPoint] = []
    /// How far each star is towards the Wheel (0 in Constellations, 1 on the Wheel): a line's bend follows.
    @ObservationIgnored private(set) var wheelness: [Double] = []
    /// Fading in after a library change (0 to 1).
    @ObservationIgnored private(set) var appear: [Double] = []
    /// Stars, lines and labels together, for the Reduce Motion crossfade.
    @ObservationIgnored private(set) var chartAlpha = 1.0

    /// Selection's dimming: 1, 0.8 for a harmonic neighbour, 0.4 for the rest.
    @ObservationIgnored private(set) var starAlpha: [Double] = []
    @ObservationIgnored private var starAlphaTarget: [Double] = []
    /// The bloom's strength: 1, 1.4 hovered, 1.5 dragged.
    @ObservationIgnored private(set) var glow: [Double] = []
    @ObservationIgnored private var glowTarget: [Double] = []
    /// The star's scale: 1, 0.92 pressed, 1.25 dragged (springing).
    @ObservationIgnored private(set) var scale: [Double] = []
    @ObservationIgnored private var scaleVelocity: [Double] = []
    @ObservationIgnored private var scaleTarget: [Double] = []
    /// The spikes: magnitude 1, the selected star and the dragged one.
    @ObservationIgnored private(set) var spikes: [Double] = []
    @ObservationIgnored private var spikesTarget: [Double] = []
    /// The selected star's white ring, and the fainter hover ring.
    @ObservationIgnored private(set) var ringSelected: [Double] = []
    @ObservationIgnored private var ringSelectedTarget: [Double] = []
    @ObservationIgnored private(set) var ringHover: [Double] = []
    @ObservationIgnored private var ringHoverTarget: [Double] = []
    @ObservationIgnored private(set) var lineAlpha: [Double] = []
    @ObservationIgnored private var lineAlphaTarget: [Double] = []
    /// The Wheel's 24 cells (`CamelotKey.all` order).
    @ObservationIgnored private(set) var cellAlpha: [Double] = Array(repeating: 0, count: 24)
    @ObservationIgnored private var cellAlphaTarget: [Double] = Array(repeating: 0, count: 24)
    /// The dial: its rim drawn on from 12 o'clock (0 to 1), and its cells, codes and ticks faded in.
    @ObservationIgnored private(set) var dialTrim = 0.0
    @ObservationIgnored private(set) var dialFade = 0.0
    @ObservationIgnored private(set) var hubAlpha = 0.0
    /// The nebulae (docs/design/desk/2026-11-17-nebula.md), pre-rendered off the main actor: the Wheel's,
    /// the Constellations', and the selection's brighter overlays, crossfading as it moves.
    @ObservationIgnored private(set) var wheelField: NebulaField?
    @ObservationIgnored private(set) var constellationField: NebulaField?
    @ObservationIgnored private(set) var wheelFieldAlpha = 0.0
    @ObservationIgnored private(set) var constellationFieldAlpha = 0.0
    @ObservationIgnored private(set) var litFields: [LitField] = []
    @ObservationIgnored private var wantedWheelRecipe: NebulaRecipe?
    @ObservationIgnored private var wantedConstellationRecipe: NebulaRecipe?
    @ObservationIgnored private var wantedLitRecipe: NebulaRecipe?
    /// Find a Path's lane of cloud along the lit route (docs/design/nebula-moments.md, 2), fading in with the
    /// route's draw and out as it clears, or as the arrangement it was laid out for gives way to the other.
    @ObservationIgnored private(set) var laneFields: [LaneField] = []
    @ObservationIgnored private var wantedLaneRecipe: NebulaRecipe?
    /// The screen's scale, from the canvas: the fields render at half of it.
    var displayScale: Double = 2 {
        didSet { if displayScale != oldValue { requestNebulae() } }
    }
    /// Reduce Transparency: the nebulae at half strength.
    var reduceTransparency = false {
        didSet { if reduceTransparency != oldValue { bump() } }
    }

    /// A selection's overlay, fading in or out.
    struct LitField {
        let field: NebulaField
        let recipe: NebulaRecipe
        var alpha: Double
        var target: Double
    }

    /// A route's lane, fading in or out, and the arrangement its stars were placed for: it shows as much as that
    /// arrangement's own clouds do, so a morph crossfades it with them.
    struct LaneField {
        let field: NebulaField
        let recipe: NebulaRecipe
        let arrangement: NetworkArrangement
        var alpha: Double
        var target: Double
    }
    @ObservationIgnored private var hubAlphaTarget = 0.0
    /// The key the hub names (the selected star's, kept while it fades out).
    @ObservationIgnored private(set) var hubStar: Int?
    /// A showcase sky's words (`setWordsShown`): the stars' names, the Wheel's codes and its hub, 1 shown and 0
    /// gone, stepping evenly over 0.6s (0.2s with Reduce Motion); the scene eases it in and out.
    @ObservationIgnored private(set) var wordsAlpha = 1.0
    @ObservationIgnored private var wordsShown = true
    /// Placed labels by star, and how far each has faded in.
    @ObservationIgnored private(set) var labelSpots: [Int: LabelSpot] = [:]
    @ObservationIgnored private(set) var labelAlpha: [Int: Double] = [:]
    @ObservationIgnored private var labelTarget: [Int: Double] = [:]

    // MARK: The camera

    private(set) var zoom: Double = 1
    private(set) var center = MapPoint(x: 0, y: 0)
    /// Fitted until the chart is moved by hand.
    private(set) var isFitted = true

    // MARK: Selection and touch

    /// The selected star (docs/design/star-map.md, Tap): ringed, its neighbours lit, its nameplate shown.
    private(set) var selection: String?
    /// The star under the pointer.
    private(set) var hovered: String?
    /// The star under a finger that hasn't moved yet.
    private(set) var pressed: String?
    /// The star being dragged.
    private(set) var dragged: String?
    /// A pinch, a morph or a drag is under way: the nameplate waits.
    private(set) var isBusy = false
    /// The playing star, from the player.
    @ObservationIgnored private var playing: String?
    /// The stars for VoiceOver, where they were when the map last came to rest.
    private(set) var accessibleStars: [AccessibleStar] = []
    /// The Wheel's drawn codes and hub readout, for VoiceOver.
    private(set) var accessibleTexts: [AccessibleText] = []
    /// Whether any star in this Show has been placed by hand (Tidy Up clears them).
    private(set) var hasPins = false

    // MARK: A route

    /// A route through the sky (Find a Path): song IDs in order. Its stars are lit and the rest dim, its
    /// path draws on star to star, and the camera frames it.
    private(set) var route: [String] = []
    @ObservationIgnored private(set) var routeIndices: [Int] = []
    /// How many hops of the route have drawn on (fractional while one draws).
    @ObservationIgnored private(set) var routeProgress = 0.0
    @ObservationIgnored private var routeStart: CFTimeInterval?
    /// The route waits for its visitors to be charted before the camera frames it.
    @ObservationIgnored private var routeNeedsFraming = false
    /// A route's unlinked stops, charted only while it shows (Linked Songs): drawn as open rings.
    @ObservationIgnored private(set) var visitorIndices: Set<Int> = []
    /// Visitors fading out as their route clears, before the chart lets them go.
    @ObservationIgnored private var leaving: (indices: [Int], start: CFTimeInterval)?
    /// With a star selected, a long press on another asks for a path between them: (from, to).
    @ObservationIgnored var onPathTo: ((String, String) -> Void)?

    /// The week card's sky (`setStillWeek`): the stars lit at full strength over a sky at `StillHighlight.dim`,
    /// and the hops drawn whole as a lit path. Nil everywhere else.
    struct StillHighlight {
        struct Hop: Hashable {
            let from: Int
            let to: Int
        }

        /// Every star and line not lit, at a quarter of its strength (docs/design/week-card.md, The map band).
        static let dim = 0.25

        var lit: Set<Int>
        var hops: [Hop]
    }

    @ObservationIgnored private var highlight: StillHighlight?

    // MARK: Onboarding's sample sky (App/Onboarding/OnboardingSky.swift)

    /// Stars whose nameplates show together, beside the selection's: onboarding's Keys page shows three.
    var featured: [String] = []
    /// Stars a showcase sky's nameplate names (onboarding): their own labels stay out, so the plate never
    /// sits over the label it replaces. Set before `relabel`.
    var plated: [String] = []
    /// Words set beside a route's stars (onboarding's Now and Request), by star ID: each goes on the far side
    /// of its star from the star's label, and the other labels keep clear of it, as of a route label. Set
    /// before `setRoute`.
    @ObservationIgnored var routeWords: [String: String] = [:]
    /// Where each of `routeWords` sits, by star ID: a rect relative to the star's centre on screen, placed by
    /// `relabel` with the route's labels.
    @ObservationIgnored private(set) var routeWordSpots: [String: CGRect] = [:]
    /// Where each plated star's nameplate sits, by star ID: a rect relative to the star's centre on screen,
    /// placed by `relabel` after the labels. A plated star with none found no room for its plate: it keeps its
    /// label, and `StarNameplateLayer` draws no plate.
    @ObservationIgnored private(set) var plateSpots: [String: CGRect] = [:]
    /// Each placed nameplate's opacity as drawn (`StarNameplateLayer`), stepped on the labels' clock, so a plate
    /// fades in as its star's label fades out and a star shows its name or its plate, never neither. A SwiftUI
    /// transition ran apart from the labels: on the Mac, Tidewater's label had gone and its plate, placed a
    /// moment later once measured, hadn't come in when the shot was taken (2026-11-29).
    @ObservationIgnored private(set) var plateAlpha: [String: Double] = [:]
    @ObservationIgnored private var plateTarget: [String: Double] = [:]
    /// The farthest a nameplate may sit from its star's core, to its nearest edge; held so, the plates are
    /// placed before the labels, which keep clear of them. Nil lets a plate go anywhere clear in the sky,
    /// after the labels. Onboarding's Keys page sets 24 (the art director's ruling, 2026-11-28: a plate sits
    /// beside its star or isn't shown).
    @ObservationIgnored var plateReach: CGFloat?
    /// In the Wheel, with `plateReach`: a plate with no room that near its star may sit straight out from the
    /// dial's centre past its star's own code instead, on the line from the centre through the code, beyond the
    /// code and the star, its near edge within `plateReach` of the code, so star, code and plate read as one
    /// line. Onboarding sets it (the group A gate, 2026-11-28: a nameplate sits beside its star on every device,
    /// or isn't drawn).
    @ObservationIgnored var platesOutward = false
    /// The nameplates' sizes as drawn, by star ID (`StarNameplateLayer` measures them).
    @ObservationIgnored private var plateSizes: [String: CGSize] = [:]
    /// A nameplate's size before it's measured.
    private static let plateEstimate = CGSize(width: 150, height: 66)

    /// A nameplate measured: placed again when its size has changed, once for all the plates a type size
    /// change resizes together.
    func setPlateSize(_ size: CGSize, for id: String) {
        if let old = plateSizes[id], abs(old.width - size.width) < 1, abs(old.height - size.height) < 1 { return }
        plateSizes[id] = size
        guard plated.contains(id), !platesNeedPlacing else { return }
        platesNeedPlacing = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.platesNeedPlacing = false
            self.relabel()
        }
    }
    @ObservationIgnored private var platesNeedPlacing = false
    /// The route words' type size (semibold).
    static let routeWordPointSize: CGFloat = 13
    /// How far apart labels keep (the stars' cores and the codes keep `NetworkLabels.padding`): the padding on the map,
    /// more in onboarding's sky.
    @ObservationIgnored var labelClearance = NetworkLabels.padding
    /// A route's labels may slide half their width off their stars to keep off the stars' own lines
    /// (`NetworkLabels.slidingSpots`), and the other labels keep off the route's lines (onboarding's sky). The
    /// map's stay centred, as before.
    @ObservationIgnored var routeLabelsSlide = false
    /// Fit's closest zoom: 1.5 for a library, more for the 18-song sample so it fills its part of the window.
    @ObservationIgnored var fitMaximumZoom = NetworkCamera.fitMaximumZoom
    /// Where Fit frames the chart, as insets from the visible area (negative reaches past it): onboarding's page 4
    /// frames its sky above the words (docs/design/onboarding.md, Page 4 with six ways in), stars and lines alone
    /// (`framedFit`). The viewport stays as it is, so setting them moves only the camera, and `fit(animated:)` eases
    /// it there. Zero everywhere else, where Fit is as it was.
    @ObservationIgnored var fitInsets = EdgeInsets()
    /// The first look's arrival (`playIntro`): each star's fade-in start, and each line's draw-on.
    @ObservationIgnored private var intro: Intro?
    /// How far each line has drawn on, 0 to 1, while the intro runs; empty once every line is whole.
    @ObservationIgnored private(set) var lineDraw: [Double] = []

    // MARK: Motion

    @ObservationIgnored let clock = StarMapClock()
    @ObservationIgnored private var memoryObserver: (any NSObjectProtocol)?

    isolated deinit {
        if let memoryObserver { NotificationCenter.default.removeObserver(memoryObserver) }
    }
    @ObservationIgnored private var lastStep: CFTimeInterval = 0
    @ObservationIgnored private var cameraMove: CameraMove?
    @ObservationIgnored private var momentum: CGVector?
    @ObservationIgnored private var morph: Morph?
    @ObservationIgnored private var pluck: Pluck?
    @ObservationIgnored private var sim: NetworkSimulation?
    @ObservationIgnored private var simTime = 0.0
    @ObservationIgnored private var simFrame = 0
    @ObservationIgnored private var simFreeCount = 0
    @ObservationIgnored private var needsRest = false
    @ObservationIgnored private var restScheduled = false

    // MARK: Touch

    @ObservationIgnored private var touch = Touch.idle
    @ObservationIgnored private var touchIsDown = false
    @ObservationIgnored private var lastTouchLocation: CGPoint = .zero
    @ObservationIgnored private var panSamples: [(time: CFTimeInterval, point: CGPoint)] = []
    @ObservationIgnored private var pinchStart: (camera: StarMapCamera, anchor: CGPoint)?
    @ObservationIgnored private var lastTap: (star: Int?, time: CFTimeInterval, point: CGPoint)?
    @ObservationIgnored private var longPressSerial = 0
    @ObservationIgnored private var longPressed = false

    // MARK: Layout bookkeeping

    @ObservationIgnored private var computed: NetworkLayout?
    @ObservationIgnored private var computedKey: LayoutKey?
    @ObservationIgnored private var wantedKey: LayoutKey?
    @ObservationIgnored private var songIDs: [String] = []
    @ObservationIgnored private var allTransitions: [StarhopCore.Transition] = []
    @ObservationIgnored private var pins: [String: MapPoint] = [:]
    /// Whether the stars dragged in Links are kept in the app's defaults, the person's pins: not on the sample
    /// sky's map (`WindowMap(isSample:)`), whose pins stay in memory and go with it.
    @ObservationIgnored var keepsPins = true {
        didSet {
            guard !keepsPins else { return }
            pins = [:]
            hasPins = false
        }
    }
    @ObservationIgnored private var computeSerial = 0
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var readingRank: [String: Int] = [:]
    /// The names' point size, from the canvas's Dynamic Type (`setLabelFontSize`): 11 at the default size, 22
    /// at most. A still sky (the share card) keeps 11.
    private(set) var labelFontSize: CGFloat = 11
    /// How much larger than the chart's zoom a still sky draws its names, in the chart's own units: 1, except on a pair
    /// or week card zoomed out past 1x, whose names keep their 1x size (`CardCamera.frame`'s `namesKeepSize`), so
    /// they're measured, placed and drawn at 1 ÷ its zoom here and the picture's scale brings them back to 11pt.
    private(set) var stillNameScale: CGFloat = 1
    /// Each title as set at the widest a name may be drawn (which differs by arrangement and size); nil for one
    /// too long for two lines, which isn't drawn.
    @ObservationIgnored private var labelTexts: [LabelTextKey: LabelText?] = [:]
    /// The most lines a name takes on a card's still sky (docs/design/pair-card.md, When a name won't fit): three, past
    /// which it isn't drawn; nil on the pair card, whose two stars always carry their names in as many as they take.
    @ObservationIgnored private var stillNameLineLimit: Int? = NetworkLabels.cardLineLimit
    /// Where a card's names go, top to bottom, in the chart's units: its map band and `CardCamera.nameSpill` over and
    /// under it, so a name never crosses the type round the band. Nil off a card.
    @ObservationIgnored private var stillLabelRows: ClosedRange<Double>?

    private struct LabelTextKey: Hashable {
        let title: String
        let maximum: Double
        let fontSize: CGFloat
        let lineLimit: Int?
    }

    init(device: MapDevice, isStill: Bool = false) {
        self.device = device
        self.isStill = isStill
        if isStill {
            reduceMotion = true
            return
        }
        clock.onTick = { [weak self] now in self?.step(now) }
        NebulaCache.watchMemory()
        memoryObserver = NotificationCenter.default.addObserver(
            forName: NebulaCache.memoryWarning, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.memoryWarned() }
        }
        pins = Self.loadPins()
        hasPins = !pins.isEmpty
    }

    static let logger = Logger(subsystem: "com.christoforakis.starhop", category: "starmap")
    /// Intervals for Instruments' os_signpost track: "First draw" (from the sky asked to show to the frame
    /// after its stars are placed), and the steps inside it.
    nonisolated static let signposter = OSSignposter(subsystem: "com.christoforakis.starhop", category: "starmap")

    // MARK: - Geometry

    /// The share card's virtual viewport uses the route's usual Fit as its unit of distance.
    @ObservationIgnored private var stillBaseZoom = 1.0
    var projectionZoom: Double { zoom * stillBaseZoom }

    /// Where layout point (0, 0) lands on screen.
    var origin: CGPoint {
        CGPoint(x: viewport.safeCenter.x - center.x * projectionZoom, y: viewport.safeCenter.y - center.y * projectionZoom)
    }

    func screen(_ p: MapPoint) -> CGPoint {
        let o = origin
        return CGPoint(x: o.x + p.x * projectionZoom, y: o.y + p.y * projectionZoom)
    }

    /// A star's centre in the full-bleed canvas's own coordinates (the frame MapScreen measures as
    /// `fullFrame`, origin at its top-left), with the camera as it is now; nil if the star isn't placed.
    /// For the fly in and out of the tree.
    func screenPoint(of id: String) -> CGPoint? {
        guard isPlaced, let i = indexByID[id], i < positions.count else { return nil }
        return screen(positions[i])
    }

    func layoutPoint(_ s: CGPoint) -> MapPoint {
        let o = origin
        return MapPoint(x: (s.x - o.x) / projectionZoom, y: (s.y - o.y) / projectionZoom)
    }

    var starScale: Double { NetworkMetrics.starScale(zoom: zoom) }

    /// A star's core radius on screen now.
    func coreRadius(_ i: Int) -> Double {
        looks[i].magnitude.coreDiameter / 2 * starScale * scale[i]
    }

    func index(of id: String) -> Int? { indexByID[id] }

    /// The visible area, in the canvas's coordinates.
    var visibleRect: CGRect {
        CGRect(
            x: viewport.insets.leading, y: viewport.insets.top, width: viewport.safeSize.width, height: viewport.safeSize.height
        )
    }

    /// 24 on iPhone, 40 on iPad and the Mac.
    var fitMargin: Double { device == .phone ? 24 : 40 }

    /// The window's screen takes touch (a touchscreen MacBook; `isTouchScreen`), so the Mac's sky reaches
    /// for a finger as the iPad's does.
    var isTouchScreen = false

    /// A finger may be working the sky: iPhone and iPad, and a Mac on a touchscreen. Taps reach further, a
    /// long press selects a star (its nameplate holds the menu a finger can't right-click for), and a pan
    /// carries on.
    private var isTouchDevice: Bool { device != .mac || isTouchScreen }

    // MARK: - The library

    /// Where re-keyed songs moved, from the library: the selection and a star waiting to be shown follow them.
    @ObservationIgnored private var aliases = SongAliasMap([])

    /// The library's songs, transitions and titles, on every change to it.
    func setLibrary(
        songs: [Song], transitions: [StarhopCore.Transition], titles: [String: String], graph: TransitionGraph,
        aliases: SongAliasMap = SongAliasMap([])
    ) {
        self.aliases = aliases
        var songs = songs
        var transitions = transitions
        var titles = titles
        var graph = graph
        #if DEBUG
        if let count = DebugFlags.double("StarhopNetworkSynthetic").map(Int.init), count > 0 {
            let linked = DebugFlags.double("StarhopNetworkSyntheticLinked").map(Int.init)
            let synthetic = StarMapDebug.library(count: count, linked: linked)
            songs = synthetic.songs
            transitions = synthetic.transitions
            titles = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0.title) })
            graph = TransitionGraph(transitions)
        }
        #endif
        songIDs = songs.map(\.id).sorted()
        allTransitions = transitions
        self.transitions = Dictionary(transitions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.songs = Dictionary(
            songs.map { ($0.id, StarSong(title: $0.display.title, artists: $0.display.artists, key: $0.effectiveKey, bpm: $0.effectiveBPM)) },
            uniquingKeysWith: { first, _ in first }
        )
        // When each key arrived, which orders its key's group in the belt: a key found takes its group's next
        // spare slot. A key set by hand on a song with none found counts from when the song came in, so an
        // edit to the song never moves its star.
        var keyDates: [String: Double] = [:]
        for song in songs where song.effectiveKey != nil {
            keyDates[song.id] = (song.key?.date ?? song.addedAt).timeIntervalSinceReferenceDate
        }
        self.keyDates = keyDates
        self.titles = titles
        self.graph = graph
        // A title's set name depends on the title alone (and the size and width it was set at, in its key), so
        // it outlives a library change: at accessibility sizes setting 2,000 long titles again took about 100ms.
        // Old titles go once there are far more than songs.
        if labelTexts.count > 4 * max(songs.count, 500) { labelTexts = [:] }
        // A re-keyed song keeps its place (the Apple Music backfill). Other windows' new pins wait until this
        // sky shows again, so a library change never rearranges the sky on its own.
        refreshPins(takingOthers: false)
        beginFirstDraw()
        update()
        // A new rating, status or key restyles the chart in place. With the sky away (One Song, or the Map
        // before it first shows) it waits: entering lays the looks out afresh (`rebuild`).
        if let layout {
            if isActive { restyle(layout) } else { needsRestyle = true }
        }
    }

    /// The library changed while the sky was away: its looks are redone as it enters.
    @ObservationIgnored private var needsRestyle = false
    /// When each song's key arrived, in seconds (`setLibrary`).
    @ObservationIgnored private var keyDates: [String: Double] = [:]

    /// Show changed (More, the View menu, the empty state's button). The constellations stay where they are:
    /// both Shows lay them out alike, with the same pins.
    func setShow(_ newValue: NetworkShow) {
        guard newValue != show else { return }
        show = newValue
        update()
    }

    /// Constellations or the Wheel. A placed chart morphs from one to the other; one still waiting to be
    /// placed opens in it.
    func setArrangement(_ newValue: NetworkArrangement, animated: Bool = true) {
        guard newValue != arrangement else { return }
        arrangement = newValue
        requestLaneNebula()
        guard isPlaced, !looks.isEmpty else { return }
        // A waiting belt takes its places first, so the morph lands on them.
        if beltRelease != nil { releaseBelt() }
        endDrag()
        settleSimulationNow()
        startMorph(to: newValue, animated: animated)
    }

    /// What the constellations are made from: the forces' part of the chart, the same under either Show.
    private struct CoreKey: Hashable {
        let songs: [String]
        let transitions: [String]
        let pins: [String: MapPoint]
    }

    /// What a chart is made from.
    private struct LayoutKey: Hashable {
        let core: CoreKey
        let show: NetworkShow
        /// A route's unlinked stops, charted while the route shows (Linked Songs only).
        let visitors: [String]
        /// All Songs: the belt's songs (the unlinked ones) and their keys, which order the belt.
        let belt: [String: CamelotKey?]
        /// When those keys arrived, which orders each key's songs (`NetworkLayout.addingBelt`).
        let beltKeyDates: [String: Double]
    }

    /// Constellations computed this run, for every window.
    private static var cache: [CoreKey: NetworkLayout] = [:]
    private static var cacheOrder: [CoreKey] = []
    private static let cacheSize = 8
    /// A chart with this many linked songs is laid out at once; a bigger one off the main actor. (The belt
    /// is quick, so every song counts only under the forces.)
    private static let synchronousLimit = 120

    private func key() -> LayoutKey {
        let known = Set(songIDs)
        let kept = allTransitions
            .filter { !$0.isDeleted && $0.from != $0.to && known.contains($0.from) && known.contains($0.to) }
        let linking = kept.map(\.id).sorted()
        let linked = Set(kept.flatMap { [$0.from, $0.to] })
        var visitors: [String] = []
        var belt: [String: CamelotKey?] = [:]
        var beltKeyDates: [String: Double] = [:]
        if show == .linked, route.count > 1 {
            visitors = Array(Set(route.filter { known.contains($0) && !linked.contains($0) })).sorted()
        }
        if show == .all {
            for id in songIDs where !linked.contains(id) {
                // `.some` even with no key: assigning the optional chain itself left the song out altogether.
                let key: CamelotKey? = songs[id]?.key.map(Camelot.toCamelot)
                belt[id] = .some(key)
                if key != nil { beltKeyDates[id] = keyDates[id] }
            }
        }
        return LayoutKey(
            core: CoreKey(songs: songIDs, transitions: linking, pins: pins), show: show, visitors: visitors, belt: belt,
            beltKeyDates: beltKeyDates
        )
    }

    /// Lays the chart out again if what it's made from has changed. The forces lay out his constellations
    /// alone (cached by them); then All Songs belts the unlinked songs round them, or a route's visitors go
    /// beside the stops they join, so nothing in a constellation moves for either
    /// (docs/design/desk/2026-11-17-nebula-build.md, 1; docs/design/usability-1.md, 2).
    private func update() {
        guard isActive else { return }
        let key = key()
        guard key != wantedKey else { return }
        wantedKey = key
        if let cached = Self.cache[key.core] {
            take(finishing(cached, key), key: key)
            return
        }
        if key.core.songs.count - key.belt.count <= Self.synchronousLimit {
            let layout = NetworkLayout.compute(songIDs: key.core.songs, transitions: allTransitions, show: .linked, pins: key.core.pins)
            Self.store(layout, key: key.core)
            take(finishing(layout, key), key: key)
            return
        }
        computeSerial += 1
        let serial = computeSerial
        let songs = key.core.songs, transitions = allTransitions, pins = key.core.pins
        Task { @MainActor [weak self] in
            let layout = await Task.detached(priority: .userInitiated) {
                NetworkLayout.compute(songIDs: songs, transitions: transitions, show: .linked, pins: pins)
            }.value
            Self.store(layout, key: key.core)
            guard let self, self.computeSerial == serial, self.wantedKey == key else { return }
            self.take(self.finishing(layout, key), key: key)
        }
    }

    /// The constellations with All Songs' belt round them, or a route's visitors beside the stops they join.
    private func finishing(_ core: NetworkLayout, _ key: LayoutKey) -> NetworkLayout {
        if key.show == .all {
            return core.addingBelt(
                key.belt.keys, keys: key.belt.compactMapValues { $0 }, pins: key.core.pins, keyedAt: key.beltKeyDates
            )
        }
        guard !key.visitors.isEmpty else { return core }
        return core.addingVisitors(core.visitorPlaces(route: route, visitors: Set(key.visitors)))
    }

    private static func store(_ layout: NetworkLayout, key: CoreKey) {
        if cache[key] == nil {
            cacheOrder.append(key)
            if cacheOrder.count > cacheSize { cache[cacheOrder.removeFirst()] = nil }
        }
        cache[key] = layout
    }

    /// A new chart: placed at once the first time, gliding from the old one after. A chart of the same stars
    /// and lines whose constellations haven't moved (a belt song found its key) only moves the belt's stars
    /// that changed place, once.
    private func take(_ new: NetworkLayout, key: LayoutKey) {
        if isPlaced, isActive, let current = computed, dragged == nil, sim == nil, morph == nil,
           Self.beltOnlyMoved(from: current, to: new) {
            // A key found moves its own star. One that lays the whole belt out anew waits while the library
            // is still finding keys (`holdBelt`).
            if arrangement == .constellations, isLibraryWorking, !beltDue,
               Self.beltLaidOut(from: current, shownKey: computedKey, to: new, key: key) {
                holdBelt(for: Self.beltLongestHold)
                return
            }
            beltDue = false
            cancelBeltHold()
            computed = new
            computedKey = key
            let oriented = orient(new)
            self.layout = oriented
            constellation = oriented.stars.map(\.position)
            requestNebulae()
            if arrangement == .constellations { startArrival(to: constellation) }
            return
        }
        // A new chart takes in every key: nothing is left waiting.
        beltDue = false
        cancelBeltHold()
        endDrag()
        sim = nil
        computed = new
        computedKey = key
        let oldIDs = looks.map(\.id)
        let oldPositions = positions
        let wasPlaced = isPlaced && !looks.isEmpty
        let oriented = orient(new)
        layout = oriented
        rebuild(oriented)
        guard wasPlaced, isActive, !viewport.isEmpty else {
            isPlaced = false
            placeWhenReady()
            return
        }
        // Glide: each star that stays moves from where it was; new ones fade in where they land.
        var from = targets(for: arrangement)
        var fresh: [Int] = []
        let oldIndex = Dictionary(uniqueKeysWithValues: oldIDs.enumerated().map { ($1, $0) })
        for (i, look) in looks.enumerated() {
            if let j = oldIndex[look.id], j < oldPositions.count {
                from[i] = oldPositions[j]
            } else {
                fresh.append(i)
            }
        }
        for i in fresh { appear[i] = 0 }
        positions = from
        let wasFitted = isFitted
        startGlide(from: from, to: targets(for: arrangement), fit: wasFitted && !routeNeedsFraming)
        // A route whose visitors just joined the chart frames now that they have places.
        if routeNeedsFraming, routeIndices.count > 1 {
            routeNeedsFraming = false
            frameRoute()
        }
        showPendingStar()
    }

    // MARK: - The belt waits while keys are found, when it must

    /// The library is finding keys (in Apple Music, in previews, in music files), from the Map
    /// (`LibraryWork`). When it stops, a belt that was waiting takes its places.
    @ObservationIgnored var isLibraryWorking = false {
        didSet { if oldValue, !isLibraryWorking, beltRelease != nil { releaseBelt() } }
    }
    @ObservationIgnored private var beltRelease: Task<Void, Never>?
    /// The next belt-only chart is taken, not held (`releaseBelt`).
    @ObservationIgnored private var beltDue = false
    /// The longest the belt waits while keys keep coming.
    static let beltLongestHold = Duration.seconds(30)

    /// All Songs' belt keeps spare slots (docs/plans/belt-stable-slots.md), so a key found moves only its own
    /// star. When a key's group outgrows its slots, or the no-key songs' slots step down, the whole belt is laid
    /// out anew; while the library finds keys that waits, and the belt rearranges once when the work stops or
    /// every 30 seconds, whichever comes first. The found star takes its key's colour at once.
    private func holdBelt(for wait: Duration) {
        guard beltRelease == nil else { return }
        beltRelease = Task { @MainActor [weak self] in
            try? await Task.sleep(for: wait)
            guard let self, !Task.isCancelled else { return }
            self.beltRelease = nil
            self.releaseBelt()
        }
    }

    private func cancelBeltHold() {
        beltRelease?.cancel()
        beltRelease = nil
    }

    /// The belt takes the places it waited for: the latest chart, taken now (or when its layout lands).
    private func releaseBelt() {
        cancelBeltHold()
        guard isActive else { return }
        // Never under a finger: a drag, the forces round it or a morph finish first.
        if dragged != nil || sim != nil || morph != nil {
            holdBelt(for: .seconds(2))
            return
        }
        beltDue = true
        wantedKey = nil
        update()
    }

    /// How many belt stars a key found may move before the belt counts as laid out anew: the odd song with no
    /// key steps into the slot the found one left.
    private static let beltStrays = 6

    /// Whether `new` moves belt stars other than the ones whose keys changed, beyond a few strays: a key's
    /// group outgrew its slots, or the no-key slots stepped down, and the whole belt took new places.
    private static func beltLaidOut(from old: NetworkLayout, shownKey: LayoutKey?, to new: NetworkLayout, key: LayoutKey) -> Bool {
        var moved = 0
        for (a, b) in zip(old.stars, new.stars) where a.position != b.position && new.belt.contains(a.id) {
            if shownKey?.belt[a.id] != key.belt[a.id] { continue }
            moved += 1
            if moved > beltStrays { return true }
        }
        return false
    }

    /// Whether `new` is `old` with only its belt rearranged: the same stars and lines, every constellation
    /// star where it was (both unturned).
    private static func beltOnlyMoved(from old: NetworkLayout, to new: NetworkLayout) -> Bool {
        guard old.show == .all, new.show == .all, old.belt == new.belt, old.stars.count == new.stars.count,
              old.lines.map(\.id) == new.lines.map(\.id) else { return false }
        for (a, b) in zip(old.stars, new.stars) {
            guard a.id == b.id else { return false }
            if !new.belt.contains(a.id), a.position != b.position { return false }
        }
        return true
    }

    /// Restyles the chart's looks (keys, ratings, status) in place. A new key or tempo moves its star on the
    /// Wheel, once (docs/design/usability-1.md, 2): from the "No key yet" cluster to its key's place.
    private func restyle(_ layout: NetworkLayout) {
        let positionsNow = positions
        rebuildLooks(layout)
        if positionsNow.count == looks.count { positions = positionsNow }
        if !viewport.isEmpty { computeWheel() }
        if isPlaced, arrangement == .wheel, wheelTargets.count == positions.count {
            startArrival(to: wheelTargets)
        }
        updateEmphasis()
        bump()
    }

    // MARK: - A key arrives

    /// Stars moving to a new place because what they show changed (a key found, a belt rearranged): each
    /// once, 0.4s easing out, or with Reduce Motion fading out where it was and in where it goes. Nothing
    /// else moves, and labels stay put but the moving stars'.
    struct Arrival {
        let start: CFTimeInterval
        let from: [Int: MapPoint]
        let to: [Int: MapPoint]
        let crossfade: Bool
        static let duration = 0.4
    }

    @ObservationIgnored private var arrival: Arrival?

    /// Moves the stars whose place isn't `targets` there. Waits (rest() tries again) while a morph, a drag, the
    /// forces or a pluck has them.
    private func startArrival(to targets: [MapPoint]) {
        guard isPlaced, targets.count == positions.count else { return }
        guard morph == nil, dragged == nil, sim == nil, pluck == nil else {
            needsRest = true
            return
        }
        var from: [Int: MapPoint] = [:], to: [Int: MapPoint] = [:]
        for i in positions.indices {
            // One still on its way keeps going from where it is.
            let now = positions[i]
            guard hypot(now.x - targets[i].x, now.y - targets[i].y) > 0.01 else { continue }
            from[i] = now
            to[i] = targets[i]
        }
        if let arrival {
            // Stars of an earlier arrival that aren't moving again land now, faded in.
            for (i, p) in arrival.to where to[i] == nil && i < positions.count {
                positions[i] = p
                if i < appear.count { appear[i] = 1 }
            }
        }
        guard !to.isEmpty else {
            arrival = nil
            return
        }
        arrival = Arrival(start: CACurrentMediaTime(), from: from, to: to, crossfade: reduceMotion)
        for i in to.keys where labelSpots[i] != nil { labelTarget[i] = 0 }
        needsRest = true
        kick()
    }

    /// Something else takes the stars over (a morph, a glide, a drag, a new size): an arrival under way stops,
    /// its stars whole again wherever that puts them.
    private func cancelArrival() {
        guard let arrival else { return }
        for i in arrival.to.keys where i < appear.count { appear[i] = 1 }
        self.arrival = nil
    }

    private func stepArrival(_ now: CFTimeInterval) -> Bool {
        guard let arrival else { return false }
        let t = min(1, max(0, now - arrival.start) / Arrival.duration)
        for (i, target) in arrival.to where i < positions.count {
            if arrival.crossfade {
                // Out where it was, then in where it goes.
                if t < 0.5 {
                    if i < appear.count { appear[i] = 1 - 2 * t }
                } else {
                    positions[i] = target
                    if i < appear.count { appear[i] = 2 * t - 1 }
                }
            } else if let start = arrival.from[i] {
                let eased = 1 - pow(1 - t, 3)
                positions[i] = MapPoint(x: start.x + (target.x - start.x) * eased, y: start.y + (target.y - start.y) * eased)
            }
        }
        guard t >= 1 else { return true }
        for (i, target) in arrival.to where i < positions.count {
            positions[i] = target
            if i < appear.count { appear[i] = 1 }
        }
        self.arrival = nil
        needsRest = true
        return false
    }

    private func orient(_ layout: NetworkLayout) -> NetworkLayout {
        guard !viewport.isEmpty else { return layout }
        return layout.oriented(width: viewport.size.width, height: viewport.size.height)
    }

    /// Fresh per-star state for a new chart.
    private func rebuild(_ layout: NetworkLayout) {
        // An arrival's stars are the old chart's.
        arrival = nil
        rebuildLooks(layout)
        let n = looks.count
        constellation = layout.stars.map(\.position)
        computeWheel()
        positions = targets(for: arrangement)
        wheelness = Array(repeating: arrangement == .wheel ? 1 : 0, count: n)
        appear = Array(repeating: 1, count: n)
        starAlpha = Array(repeating: 1, count: n)
        starAlphaTarget = starAlpha
        glow = Array(repeating: 1, count: n)
        glowTarget = glow
        scale = Array(repeating: 1, count: n)
        scaleVelocity = Array(repeating: 0, count: n)
        scaleTarget = scale
        spikes = looks.map { $0.magnitude.hasSpikes ? 1 : 0 }
        spikesTarget = spikes
        ringSelected = Array(repeating: 0, count: n)
        ringSelectedTarget = ringSelected
        ringHover = ringSelected
        ringHoverTarget = ringSelected
        lineAlpha = lines.map(\.restOpacity)
        lineAlphaTarget = lineAlpha
        labelSpots = [:]
        labelAlpha = [:]
        labelTarget = [:]
        plateAlpha = [:]
        plateTarget = [:]
        // A re-keyed song keeps its selection under its new ID (the Apple Music backfill); a gone one loses it.
        if let selection, indexByID[selection] == nil { self.selection = charted(selection) }
        if let pendingStar, indexByID[pendingStar] == nil { self.pendingStar = charted(pendingStar) }
        if let hovered, indexByID[hovered] == nil { self.hovered = nil }
        pressed = nil
        dragged = nil
        hubStar = selection.flatMap { indexByID[$0] }
        hubAlpha = 0
        routeIndices = route.compactMap { indexByID[$0] }
        visitorIndices = layout.show == .linked ? Set(looks.indices.filter { looks[$0].links == 0 }) : []
        leaving = nil
        let order: [String] = arrangement == .wheel
            ? WheelLayout.readingOrder(wheelEntries())
            : NetworkOrder.reading(layout, graph: graph, titles: titles)
        readingRank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        updateEmphasis(immediately: true)
    }

    /// The star `id` is charted as now: itself, or the ID an alias moved it to; nil if neither is charted.
    private func charted(_ id: String) -> String? {
        if indexByID[id] != nil { return id }
        let moved = aliases.resolve(id)
        return indexByID[moved] != nil ? moved : nil
    }

    private func rebuildLooks(_ layout: NetworkLayout) {
        needsRestyle = false
        indexByID = [:]
        looks = layout.stars.enumerated().map { i, star in
            indexByID[star.id] = i
            let key = songs[star.id]?.key
            return StarLook(
                id: star.id, links: star.links, magnitude: StarMagnitude(links: star.links), key: key,
                camelot: key.map(Camelot.toCamelot),
                base: key.map(KeyPalette.base) ?? Color.ink3,
                glow: key.map { KeyPalette.color($0, scheme: .dark) } ?? Color.ink3
            )
        }
        linesOfStar = Array(repeating: [], count: looks.count)
        lines = layout.lines.enumerated().map { index, line in
            linesOfStar[line.from].append(index)
            linesOfStar[line.to].append(index)
            let transition = transitions[line.id] ?? line.transition
            let style: LineLook.Style = if transition.kind == .mashup {
                .dotted
            } else {
                switch transition.status {
                case .idea, .heard: .dashed
                case .tested, .played: .solid
                }
            }
            // The ends take the keys the songs are played in for this hop, when set (as the tree's lines
            // do); the stars, and the chord's shape, keep each song's own key.
            let fromColor = transition.fromKey.map(KeyPalette.base) ?? looks[line.from].base
            let toColor = transition.toKey.map(KeyPalette.base) ?? looks[line.to].base
            return LineLook(
                id: line.id, from: line.from, to: line.to, fromColor: fromColor, toColor: toColor,
                fromKey: looks[line.from].camelot, toKey: looks[line.to].camelot, rating: transition.rating.value, style: style
            )
        }
        sortByTitle()
        looksVersion &+= 1
        looksRevision &+= 1
    }

    private func wheelEntries() -> [WheelLayout.Entry] {
        byTitle.map { i in
            let look = looks[i]
            return WheelLayout.Entry(id: look.id, key: look.camelot, bpm: songs[look.id]?.bpm, links: look.links)
        }
    }

    /// The stars by title (then ID), sorted once per chart: the Wheel's entries, and the labels' order after
    /// links, read them each time the map rests, and with every song shown that's up to 2,000 titles.
    @ObservationIgnored private var byTitle: [Int] = []
    /// Each star's place in `byTitle`.
    @ObservationIgnored private var titleRank: [Int] = []
    /// Bumped each time the looks are made again (a new chart, a new key or title, a belt rearranged).
    @ObservationIgnored private var looksVersion = 0
    /// The same count, observed: VoiceOver's stars read it, so their words follow a new key or title.
    private(set) var looksRevision = 0
    /// The looks and arrangement VoiceOver's reading order was last worked out for.
    @ObservationIgnored private var readingOrderFor: (Int, NetworkArrangement)?

    /// The IDs and titles `byTitle` was last sorted for, in the looks' order.
    @ObservationIgnored private var sortedTitles: [String] = []

    private func sortByTitle() {
        // A rating, a key or a note leaves every title where it was: no new sort (2,000 titles compared on
        // every library change).
        let current = looks.map { $0.id + "\u{1F}" + (titles[$0.id] ?? "") }
        guard current != sortedTitles || byTitle.count != looks.count else { return }
        sortedTitles = current
        byTitle = looks.indices.sorted { a, b in
            let ta = titles[looks[a].id] ?? looks[a].id, tb = titles[looks[b].id] ?? looks[b].id
            let c = ta.localizedStandardCompare(tb)
            return c == .orderedSame ? looks[a].id < looks[b].id : c == .orderedAscending
        }
        titleRank = Array(repeating: 0, count: looks.count)
        for (rank, i) in byTitle.enumerated() { titleRank[i] = rank }
    }

    /// The dial's radius for this screen (docs/design/star-map.md, Geometry): Fit frames the dial and its
    /// codes at zoom 1 with the usual margins. (The "No key yet" cluster hangs below; Fit makes room for it.)
    private var wheelRadius: Double {
        guard !viewport.isEmpty else { return 160 }
        let half = Double(min(viewport.safeSize.width, viewport.safeSize.height)) / 2 - device.margin
        // The codes' room grows with them (docs/design/map-larger-text.md).
        return max(60, (half - (WheelLayout.outerCodeOffset + 10) * codeScale) / WheelLayout.rimRadius)
    }

    /// The Wheel, laid out again only when a song's key, tempo or links (or the screen) changed.
    @ObservationIgnored private var wheelMemo = WheelLayout.Memo()

    private func computeWheel() {
        guard !isStill else { return }
        let wheel = wheelMemo.layout(
            wheelEntries(), radius: wheelRadius, unlinkedOutside: layout?.show == .all, codeScale: codeScale
        )
        self.wheel = wheel
        wheelTargets = looks.map { wheel.positions[$0.id] ?? MapPoint(x: 0, y: 0) }
        requestNebulae()
    }

    // MARK: - Nebulae

    /// Renders the Wheel's and the Constellations' fields for the chart as it stands (from where the stars
    /// rest, not where a drag has them), off the main actor, from the cache when it has them.
    private func requestNebulae() {
        guard !isStill, isActive, !viewport.isEmpty, !looks.isEmpty else { return }
        let wheelRecipe = wheelNebulaRecipe()
        if wheelRecipe != wantedWheelRecipe {
            wantedWheelRecipe = wheelRecipe
            render(wheelRecipe) { [weak self] field in
                guard let self, self.wantedWheelRecipe == wheelRecipe else { return }
                self.wheelField = field
            }
        }
        let constellationRecipe = constellationNebulaRecipe()
        if constellationRecipe != wantedConstellationRecipe {
            wantedConstellationRecipe = constellationRecipe
            render(constellationRecipe) { [weak self] field in
                guard let self, self.wantedConstellationRecipe == constellationRecipe else { return }
                self.constellationField = field
            }
        }
        requestLitNebula()
        requestLaneNebula()
    }

    /// Find a Path's lane along the lit route, for the arrangement on show: a new route, a route cleared, the
    /// stars come to rest somewhere new or the other arrangement chosen. The old lane fades out over 0.6s as
    /// the new one fades in (Reduce Motion: at once).
    private func requestLaneNebula() {
        let recipe = isActive && !viewport.isEmpty ? routeNebulaRecipe() : nil
        guard recipe != wantedLaneRecipe else { return }
        wantedLaneRecipe = recipe
        for k in laneFields.indices { laneFields[k].target = 0 }
        kick()
        guard let recipe else { return }
        let arrangement = arrangement
        render(recipe) { [weak self] field in
            guard let self, self.wantedLaneRecipe == recipe, let field else { return }
            self.laneFields.append(LaneField(
                field: field, recipe: recipe, arrangement: arrangement, alpha: self.reduceMotion ? 1 : 0, target: 1
            ))
            self.kick()
        }
    }

    /// The selection's overlay on the Wheel: its key's cloud brightened 1.6 times and its harmonic
    /// neighbours' 1.3 times, crossfading as the selection moves.
    private func requestLitNebula() {
        let recipe = litNebulaRecipe()
        guard recipe != wantedLitRecipe else { return }
        wantedLitRecipe = recipe
        for k in litFields.indices { litFields[k].target = 0 }
        kick()
        guard let recipe else { return }
        render(recipe) { [weak self] field in
            guard let self, self.wantedLitRecipe == recipe, let field else { return }
            self.litFields.append(LitField(field: field, recipe: recipe, alpha: self.reduceMotion ? 1 : 0, target: 1))
            self.kick()
        }
    }

    private func render(_ recipe: NebulaRecipe?, then assign: @escaping @MainActor (NebulaField?) -> Void) {
        guard let recipe else {
            assign(nil)
            bump()
            return
        }
        if let cached = NebulaCache.field(for: recipe) {
            assign(cached)
            bump()
            return
        }
        Task { @MainActor [weak self] in
            let field = await Task.detached(priority: .userInitiated) { NebulaRenderer.render(recipe) }.value
            if let field { NebulaCache.store(field, for: recipe) }
            assign(field)
            self?.bump()
        }
    }

    /// The card waits for its fields, with the lane fully visible at three times the map's strength.
    func prepareStillNebulae() async {
        guard !Task.isCancelled else { return }
        let skyRecipe = constellationNebulaRecipe()
        let laneRecipe = routeNebulaRecipe().map { base in
            var recipe = base
            for i in recipe.blobs.indices { recipe.blobs[i].peak *= 3 }
            return recipe
        }
        let cachedSky = skyRecipe.flatMap { NebulaCache.field(for: $0) }
        let cachedLane = laneRecipe.flatMap { NebulaCache.field(for: $0) }
        var sky = cachedSky
        var lane = cachedLane
        if sky == nil, let skyRecipe { sky = await NebulaRenderer.renderStill(skyRecipe) }
        if lane == nil, let laneRecipe, !Task.isCancelled { lane = await NebulaRenderer.renderStill(laneRecipe) }
        guard !Task.isCancelled else { return }
        if let skyRecipe, let sky, cachedSky == nil { NebulaCache.store(sky, for: skyRecipe) }
        constellationField = sky
        if let laneRecipe, let lane {
            if cachedLane == nil { NebulaCache.store(lane, for: laneRecipe) }
            laneFields = [LaneField(field: lane, recipe: laneRecipe, arrangement: .constellations, alpha: 1, target: 1)]
        }
    }

    /// At rest, the arrangement's own clouds show and the other's don't.
    private func setFieldsAtRest() {
        wheelFieldAlpha = arrangement == .wheel ? 1 : 0
        constellationFieldAlpha = arrangement == .constellations ? 1 : 0
    }

    /// The clouds dissolve into each other rather than morph: one eased progress over 0.05 to 0.75s, the
    /// field mix(old, new, progress), so the two add up to one whole sky and the light never dips mid-way
    /// (docs/design/desk, round 3).
    private func stepFields(_ t: Double, toWheel: Bool) {
        let u = min(max((t - 0.05) / 0.7, 0), 1)
        let eased = u * u * (3 - 2 * u)
        wheelFieldAlpha = toWheel ? eased : 1 - eased
        constellationFieldAlpha = 1 - wheelFieldAlpha
    }

    /// Half the screen's scale: the clouds are soft, so it doesn't show. Past a committed zoom of 2 they
    /// render at twice that (the image is capped at 2048 a side).
    private var nebulaScale: Double { max(1, displayScale / 2) * nebulaZoomBoost }
    @ObservationIgnored private var nebulaZoomBoost = 1.0

    /// The camera came to rest: past zoom 2 the fields render sharper; back under it, as they were.
    private func refreshNebulaScale() {
        let boost = zoom > 2 ? 2.0 : 1.0
        guard boost != nebulaZoomBoost else { return }
        nebulaZoomBoost = boost
        requestNebulae()
    }

    private func blob(at p: MapPoint, sigma: Double, color: SRGBColor, peak: Double) -> NebulaRecipe.Blob {
        NebulaRecipe.Blob(x: p.x, y: p.y, sigma: sigma, red: color.red, green: color.green, blue: color.blue, peak: peak)
    }

    /// One key's cloud on the Wheel: a main blob at its cell's centre and two satellites, seeded by the key.
    private func keyCloud(_ key: CamelotKey, index: Int, radius r: Double, peak: Double) -> [NebulaRecipe.Blob] {
        let color = KeyPalette.color(key, scheme: .dark)
        let angle = WheelLayout.angle(of: key.number)
        let band = key.letter == .b ? 0.87 : 0.57
        var blobs = [blob(at: WheelLayout.point(angle: angle, radius: band * r), sigma: 0.15 * r, color: color, peak: peak)]
        var seed = UInt64(index + 1) &* 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(UInt64(1) << 53)
        }
        for side in [-1.0, 1.0] {
            let offset = side * (6 + 4 * next()) * .pi / 180
            let distance = band * r + (next() * 2 - 1) * 0.04 * r
            blobs.append(blob(
                at: WheelLayout.point(angle: angle + offset, radius: distance), sigma: (0.08 + 0.03 * next()) * r,
                color: color, peak: peak * 0.7
            ))
        }
        return blobs
    }

    /// The Wheel's clouds: one per key, its peak by how many linked songs it holds (4% empty to 25% at six, A
    /// at 85% of B), and a small blob for each linked song where its star sits, so clusters glow. Unlinked
    /// stars add nothing (as in Constellations), so one finding its key re-renders no cloud.
    private func wheelNebulaRecipe() -> NebulaRecipe? {
        guard let wheel else { return nil }
        let r = wheel.radius
        var counts: [CamelotKey: Int] = [:]
        for look in looks where look.links > 0 { if let c = look.camelot { counts[c, default: 0] += 1 } }
        var blobs: [NebulaRecipe.Blob] = []
        for (k, key) in CamelotKey.all.enumerated() {
            let b = 0.04 + 0.035 * Double(min(counts[key] ?? 0, 6))
            blobs += keyCloud(key, index: k, radius: r, peak: key.letter == .a ? 0.85 * b : b)
        }
        for (i, look) in looks.enumerated() where look.links > 0 {
            guard let c = look.camelot, i < wheelTargets.count else { continue }
            blobs.append(blob(at: wheelTargets[i], sigma: 0.07 * r, color: KeyPalette.color(c, scheme: .dark), peak: 0.04))
        }
        let half = 1.35 * r
        return NebulaRecipe(
            minX: -half, minY: -half, width: 2 * half, height: 2 * half, scale: nebulaScale, noisePeriod: 0.6 * r,
            blobs: blobs, quietRadius: 0.3 * r
        )
    }

    /// Constellations' clouds: each linked star a blob in its key's colour, so every group has a sky of its
    /// own. Unlinked stars add nothing. 8% at a keyed star's middle (3% with no key): at 4% a phone at normal
    /// brightness showed nearly nothing, so the sky read as dots and lines on black (docs/design/nebula-moments.md,
    /// 1, Nick's "lean a little harder on nebula", 2026-11-28).
    private func constellationNebulaRecipe() -> NebulaRecipe? {
        // Wide enough that a group's blobs meet along its links (about 110pt), so a constellation shares one
        // cloud rather than each star wearing a halo.
        let sigma = 46.0
        var blobs: [NebulaRecipe.Blob] = []
        var points: [MapPoint] = []
        for (i, look) in looks.enumerated() where look.links > 0 && i < constellation.count {
            let color = look.camelot.map { KeyPalette.color($0, scheme: .dark) } ?? SRGBColor(red: 1, green: 1, blue: 1)
            blobs.append(blob(at: constellation[i], sigma: sigma, color: color, peak: look.camelot == nil ? 0.03 : 0.08))
            points.append(constellation[i])
        }
        guard !blobs.isEmpty else { return nil }
        let b = Self.bounds(of: points)
        let pad = 3 * sigma + 8
        return NebulaRecipe(
            minX: b.minX - pad, minY: b.minY - pad, width: b.width + 2 * pad, height: b.height + 2 * pad,
            scale: nebulaScale, noisePeriod: 100, blobs: blobs, quietRadius: nil
        )
    }

    /// Find a Path's lane (docs/design/nebula-moments.md, 2): while a route is lit, a blob every 40pt along each
    /// hop's curve, its colour running from the from-star's key into the to-star's (white with no key, at three
    /// eighths), sigma 18, where the stars rest in the arrangement on show. Each blob peaks at 8%, so the lane
    /// sums to about 9% along the line, as the note asks: the note's 3% a blob assumed three blobs overlapping,
    /// but 40pt apart at sigma 18 they overlap about 1.1 times, and 3% made a 3.4% lane, the faintness the
    /// constellations' clouds were just lifted out of.
    private func routeNebulaRecipe() -> NebulaRecipe? {
        // The week card's lane runs along its hops, each whole; a route's, star to star in order.
        let pairs = highlight.map { $0.hops.map { ($0.from, $0.to) } } ?? Array(zip(routeIndices, routeIndices.dropFirst()))
        guard !pairs.isEmpty else { return nil }
        let targets = targets(for: arrangement)
        let wheelness = arrangement == .wheel ? 1.0 : 0
        let sigma = 18.0, spacing = 40.0, peak = 0.08
        let white = SRGBColor(red: 1, green: 1, blue: 1)
        var blobs: [NebulaRecipe.Blob] = []
        var points: [MapPoint] = []
        let isWeek = highlight != nil
        var starBlobs: Set<Int> = []
        let hops = pairs.count
        for k in 0..<hops {
            let (i, j) = pairs[k]
            guard i < targets.count, j < targets.count, i < looks.count, j < looks.count else { continue }
            let a = targets[i], b = targets[j]
            guard let curve = StarMapGeometry.line(
                a: CGPoint(x: a.x, y: a.y), b: CGPoint(x: b.x, y: b.y), ra: 0, rb: 0, wheelness: wheelness,
                dial: .zero, fromKey: looks[i].camelot, toKey: looks[j].camelot
            ) else { continue }
            let from = looks[i].camelot.map { KeyPalette.color($0, scheme: .dark) } ?? white
            let to = looks[j].camelot.map { KeyPalette.color($0, scheme: .dark) } ?? white
            let fromPeak = looks[i].camelot == nil ? peak * 0.375 : peak
            let toPeak = looks[j].camelot == nil ? peak * 0.375 : peak
            // The curve's length, from 16 chords, sets how many blobs it takes.
            let samples = curve.points(segments: 16)
            var length = 0.0
            for m in 1..<samples.count {
                length += hypot(samples[m].x - samples[m - 1].x, samples[m].y - samples[m - 1].y)
            }
            let count = max(1, Int((length / spacing).rounded()))
            for m in 0...count {
                // A route's hop leaves its end to the next hop's start, so the last hop adds its end. The week
                // card's hops are drawn whole, and the ones that meet at a star share its blob.
                if m == 0, isWeek, !starBlobs.insert(i).inserted { continue }
                if m == count, isWeek ? !starBlobs.insert(j).inserted : k < hops - 1 { continue }
                let t = Double(m) / Double(count)
                let p = curve.point(at: t)
                let color = SRGBColor(
                    red: from.red + (to.red - from.red) * t, green: from.green + (to.green - from.green) * t,
                    blue: from.blue + (to.blue - from.blue) * t
                )
                let point = MapPoint(x: p.x, y: p.y)
                blobs.append(blob(at: point, sigma: sigma, color: color, peak: fromPeak + (toPeak - fromPeak) * t))
                points.append(point)
            }
        }
        guard !blobs.isEmpty else { return nil }
        let b = Self.bounds(of: points)
        let pad = 3 * sigma + 8
        return NebulaRecipe(
            minX: b.minX - pad, minY: b.minY - pad, width: b.width + 2 * pad, height: b.height + 2 * pad,
            scale: nebulaScale, noisePeriod: 100, blobs: blobs, quietRadius: nil
        )
    }

    /// The selected key's cloud at 0.6 more and its harmonic neighbours' at 0.3 more, added over the Wheel's.
    private func litNebulaRecipe() -> NebulaRecipe? {
        guard let wheel, let sel = selection.flatMap({ indexByID[$0] }), let c = looks[sel].camelot,
              let key = looks[sel].key else { return nil }
        let r = wheel.radius
        var counts: [CamelotKey: Int] = [:]
        for look in looks where look.links > 0 { if let k = look.camelot { counts[k, default: 0] += 1 } }
        var blobs: [NebulaRecipe.Blob] = []
        let harmonic = Camelot.compatibleKeys(key).prefix(4).map { Camelot.toCamelot($0.key) }
        for target in harmonic {
            guard let k = CamelotKey.all.firstIndex(of: target) else { continue }
            let b = 0.04 + 0.035 * Double(min(counts[target] ?? 0, 6))
            let peak = (target.letter == .a ? 0.85 * b : b) * (target == c ? 0.6 : 0.3)
            blobs += keyCloud(target, index: k, radius: r, peak: peak)
        }
        let half = 1.35 * r
        return NebulaRecipe(
            minX: -half, minY: -half, width: 2 * half, height: 2 * half, scale: nebulaScale, noisePeriod: 0.6 * r,
            blobs: blobs, quietRadius: 0.3 * r
        )
    }

    private func targets(for arrangement: NetworkArrangement) -> [MapPoint] {
        arrangement == .wheel ? wheelTargets : constellation
    }

    // MARK: - Showing

    /// The Star Map is about to show: it opens on the whole sky.
    func enter() {
        isActive = true
        // Stars placed in another window since this sky last showed.
        refreshPins(takingOthers: true)
        if firstEntered == nil { firstEntered = CACurrentMediaTime() }
        isPlaced = false
        beginFirstDraw()
        cameraMove = nil
        momentum = nil
        touch = .idle
        hovered = nil
        pressed = nil
        let key = key()
        if let computed, computedKey == key {
            wantedKey = key
            layout = orient(computed)
            rebuild(layout!)
            placeWhenReady()
        } else {
            layout = nil
            wantedKey = nil
            update()
        }
        // Either way the looks were laid out afresh; this only catches a chart that kept its looks.
        if needsRestyle, let layout { restyle(layout) }
    }

    /// The Star Map has gone: motion stops, a drag is dropped where it is.
    func leave() {
        isActive = false
        pendingStar = nil
        endDrag()
        settleSimulationNow()
        morph = nil
        pluck = nil
        cancelArrival()
        cameraMove = nil
        momentum = nil
        isPlaced = false
        hovered = nil
        pointer = nil
        isBusy = false
        // Let the display link go; the sky makes a new one when it moves again.
        clock.invalidate()
        // The fields this sky shows stay with it; the ones kept for switching back go.
        NebulaCache.purge()
        // Entering lays the latest chart out, belt and all.
        cancelBeltHold()
        beltDue = false
    }

    func disappeared() {
        screens = max(0, screens - 1)
        guard screens == 0 else { return }
        clock.stop()
        NebulaCache.purge()
    }

    /// Memory is short: the shared fields go (`NebulaCache`), and a sky that isn't showing lets its own go
    /// too, to render again when it next shows.
    private func memoryWarned() {
        guard !isActive else { return }
        wheelField = nil
        constellationField = nil
        litFields = []
        laneFields = []
        wantedWheelRecipe = nil
        wantedConstellationRecipe = nil
        wantedLitRecipe = nil
        wantedLaneRecipe = nil
    }

    func appeared() {
        screens += 1
        if isMoving { clock.start() }
    }

    /// How many screens show this sky: it outlives its screen (`WindowMap`), and while a window swaps roots
    /// the new screen can appear before the old one has gone.
    @ObservationIgnored private var screens = 0

    /// The sky has been entered (`enter`) and not left: a screen made again for the window shows it as it
    /// is rather than entering afresh.
    var isEntered: Bool { isActive }

    /// Places the chart at Fit once there's a chart and a visible area.
    private func placeWhenReady() {
        guard isActive, !isPlaced, let layout, !viewport.isEmpty else { return }
        if layout.isSwapped != orient(computed ?? layout).isSwapped {
            self.layout = orient(computed ?? layout)
            rebuild(self.layout!)
        }
        computeWheel()
        positions = targets(for: arrangement)
        wheelness = Array(repeating: arrangement == .wheel ? 1 : 0, count: looks.count)
        dialTrim = arrangement == .wheel ? 1 : 0
        dialFade = dialTrim
        setFieldsAtRest()
        chartAlpha = 1
        let camera = fitCamera(for: arrangement)
        zoom = camera.zoom
        center = camera.center
        isFitted = true
        isPlaced = true
        updateEmphasis(immediately: true)
        relabel(immediately: true)
        refreshAccessibility()
        bump()
        endFirstDraw()
        // A route given before the sky was placed frames once it is.
        if routeIndices.count > 1 {
            routeNeedsFraming = false
            routeStart = CACurrentMediaTime() + (Motion.systemReduceMotion ? 0 : 0.35)
            #if DEBUG
            if Self.takeHopSeconds != nil { routeStart = CACurrentMediaTime() }
            #endif
            routeProgress = 0
            frameRoute()
        }
        showPendingStar()
    }

    /// The visible area changed (the bars, the inspector, the sidebar, a rotation). Constellations turn for
    /// a tall canvas, the Wheel resizes to the screen, and the camera fits again if it hadn't been moved: at
    /// once, or with `easing` as Fit eases (onboarding's sky, whose insets change as its page turns).
    func viewportChanged(ring: String? = nil, easing: Bool = false) {
        guard isActive, let computed else { return }
        guard isPlaced else {
            placeWhenReady()
            return
        }
        let oriented = orient(computed)
        if let layout, oriented.isSwapped != layout.isSwapped {
            settleSimulationNow()
            self.layout = oriented
            constellation = oriented.stars.map(\.position)
        }
        computeWheel()
        if morph == nil, sim == nil, dragged == nil, pluck == nil {
            cancelArrival()
            positions = targets(for: arrangement)
        }
        if isFitted, easing {
            fit(animated: true)
        } else if isFitted {
            let camera = fitCamera(for: arrangement)
            zoom = camera.zoom
            center = camera.center
        } else {
            center = clamped(center)
            zoom = clampedZoom(zoom)
        }
        relabel()
        refreshAccessibility()
        bump()
    }

    // MARK: - The camera

    /// The fitted camera for an arrangement.
    func fitCamera(for arrangement: NetworkArrangement) -> StarMapCamera {
        guard fitInsets == EdgeInsets() else { return framedFit(for: arrangement) }
        let safe = viewport.safeSize
        switch arrangement {
        case .constellations:
            let bounds = Self.bounds(of: constellation)
            // At accessibility sizes the camera opens closer, as the names have grown (docs/design/map-larger-text.md).
            let placement = NetworkCamera.fit(
                bounds, visible: MapSize(width: safe.width, height: safe.height), margin: fitMargin,
                factor: accessibilitySize ? NetworkCamera.accessibilityFitFactor(fontSize: Double(labelFontSize)) : 1,
                maximumZoom: accessibilitySize
                    ? max(fitMaximumZoom, NetworkCamera.accessibilityFitMaximumZoom) : fitMaximumZoom
            )
            return StarMapCamera(zoom: placement.zoom, center: placement.center)
        case .wheel:
            // The dial, and below it the "No key yet" cluster when there is one, centred in the visible area;
            // with the cluster, in the part clear of the view control and the line over it, which it would
            // otherwise run under.
            let bounds = wheel?.bounds ?? MapRect(x: -200, y: -200, width: 400, height: 400)
            guard let wheel, wheel.cluster != nil else { return wheelFit(bounds, in: visibleRect) }
            let area = clearRect
            let fitted = wheelFit(bounds, in: area)
            // A tall cluster can stretch the dial to the full height, and a selected star's nameplate then had
            // nowhere to go but over the top codes and their labels (first-use walk, 2026-11-24). Unless a side
            // has room for it (`StarMapCanvas.dock`), the dial leaves a nameplate's room above its codes.
            let extent = wheel.extent * fitted.zoom
            let clearance = max(wheel.radius * WheelLayout.rimRadius * fitted.zoom + 24, extent + 6)
            let middle = Double(viewport.safeCenter.x)
            let sideRoom = max(middle - clearance - Double(area.minX) - 12, Double(area.maxX) - 12 - middle - clearance)
            let top = Double(viewport.safeCenter.y) - fitted.center.y * fitted.zoom - extent
            // The dock's need: the nameplate, its 10pt gap and the 8pt inset of the visible area.
            let need = Double(nameplateHeight) + 18
            guard sideRoom < 200, top - Double(area.minY) < need else { return fitted }
            var room = area
            room.origin.y += need
            room.size.height = max(1, room.size.height - need)
            return wheelFit(bounds, in: room)
        }
    }

    /// The room a nameplate takes with its gap beside a framed route.
    static let nameplateRoom: CGFloat = 96

    /// The tallest nameplate this sky has shown (`StarMapCanvas` measures it); before the first, about one
    /// with a two-line artist and Path From Here at the default text size. The Wheel's Fit keeps room for it
    /// above a tall "No key yet" cluster; it only grows, so a selection never moves the camera.
    @ObservationIgnored var nameplateHeight: CGFloat = 130

    /// Fit inside `fitInsets` (onboarding's page 4, whose names and codes have gone): the stars and lines alone,
    /// the Wheel by its rim, as large as fits the framed part less the margin all round, and centred in it. With
    /// no names under the stars and no codes outside the rim, nothing else needs room.
    private func framedFit(for arrangement: NetworkArrangement) -> StarMapCamera {
        let i = fitInsets, v = visibleRect
        let area = CGRect(
            x: v.minX + i.leading, y: v.minY + i.top,
            width: max(1, v.width - i.leading - i.trailing), height: max(1, v.height - i.top - i.bottom)
        )
        let bounds: MapRect
        let margin: Double
        switch arrangement {
        case .constellations:
            bounds = Self.bounds(of: constellation)
            margin = fitMargin
        case .wheel:
            let rim = (wheel?.radius ?? 200) * WheelLayout.rimRadius
            let bottom = wheel?.cluster.map { max(rim, $0.maxY + 16) } ?? rim
            bounds = MapRect(x: -rim, y: -rim, width: 2 * rim, height: rim + bottom)
            margin = device.margin
        }
        let room = (width: max(1, Double(area.width) - 2 * margin), height: max(1, Double(area.height) - 2 * margin))
        let fitted = min(room.width / max(bounds.width, 1), room.height / max(bounds.height, 1))
        let zoom = min(max(fitted, NetworkCamera.zoomRange.lowerBound), fitMaximumZoom)
        let middle = viewport.safeCenter
        return StarMapCamera(zoom: zoom, center: MapPoint(
            x: bounds.midX - Double(area.midX - middle.x) / zoom,
            y: bounds.midY - Double(area.midY - middle.y) / zoom
        ))
    }

    /// The Wheel's `bounds` as large as fits `area` (at most life size), centred in it.
    private func wheelFit(_ bounds: MapRect, in area: CGRect) -> StarMapCamera {
        let halfWidth = Double(area.width) / 2 - device.margin
        let halfHeight = Double(area.height) / 2 - device.margin
        let zoom = min(1, max(0.2, min(halfWidth / (bounds.width / 2), halfHeight / (bounds.height / 2))))
        let offset = Double(area.midY - viewport.safeCenter.y) / zoom
        return StarMapCamera(zoom: zoom, center: MapPoint(x: 0, y: bounds.midY - offset))
    }

    /// Pinch, ⌘+ and ⌘−.
    var zoomRange: ClosedRange<Double> {
        switch arrangement {
        case .constellations: return NetworkCamera.zoomRange
        case .wheel:
            let fit = fitCamera(for: .wheel).zoom
            return min(0.8, fit * 0.8)...3.0
        }
    }

    func clampedZoom(_ z: Double) -> Double {
        min(max(z, zoomRange.lowerBound), zoomRange.upperBound)
    }

    /// What the camera's middle may come to: any star (or the dial's edge) to the middle, no further.
    private var contentBounds: MapRect {
        if arrangement == .wheel, let wheel {
            return wheel.bounds
        }
        return Self.bounds(of: positions.isEmpty ? constellation : positions)
    }

    private func clamped(_ c: MapPoint) -> MapPoint {
        let b = contentBounds
        return MapPoint(x: min(max(c.x, b.minX), b.maxX), y: min(max(c.y, b.minY), b.maxY))
    }

    static func bounds(of points: [MapPoint]) -> MapRect {
        guard let first = points.first else { return MapRect(x: 0, y: 0, width: 0, height: 0) }
        var x0 = first.x, x1 = x0, y0 = first.y, y1 = y0
        for p in points.dropFirst() {
            x0 = min(x0, p.x)
            x1 = max(x1, p.x)
            y0 = min(y0, p.y)
            y1 = max(y1, p.y)
        }
        return MapRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Fit (⌘0, Fit Map, a double tap on the sky).
    func fit(animated: Bool) {
        guard isPlaced else { return }
        momentum = nil
        let target = fitCamera(for: arrangement)
        isFitted = true
        moveCamera(to: target, spring: animated && !Motion.systemReduceMotion ? .init(duration: 0.5, bounce: 0.12) : nil)
    }

    /// A showcase sky's words (onboarding's page 4 lets them go): the stars' names, the Wheel's codes and its hub
    /// fade out together, or back in, over 0.6s (0.2s with Reduce Motion), and only stars and lines stay.
    func setWordsShown(_ shown: Bool, animated: Bool) {
        wordsShown = shown
        let target = shown ? 1.0 : 0.0
        guard wordsAlpha != target else { return }
        if animated {
            kick()
        } else {
            wordsAlpha = target
            bump()
        }
    }

    /// ⌘+ and ⌘−: about the middle of the visible area.
    func zoom(by factor: Double) {
        guard isPlaced else { return }
        let target = clampedZoom(zoom * factor)
        guard target != zoom else { return }
        isFitted = false
        moveCamera(
            to: StarMapCamera(zoom: target, center: center),
            spring: Motion.systemReduceMotion ? nil : .init(duration: 0.25, bounce: 0)
        )
    }

    /// The star comes to the middle, at the zoom the chart has (`showStar`, a focus change).
    func center(on id: String) {
        guard isPlaced, let i = indexByID[id] else { return }
        isFitted = false
        moveCamera(
            to: StarMapCamera(zoom: zoom, center: positions[i]),
            spring: Motion.systemReduceMotion ? nil : .init(duration: 0.5, bounce: 0.12)
        )
    }

    private func moveCamera(to target: StarMapCamera, spring: Spring?) {
        guard let spring else {
            cameraMove = nil
            zoom = target.zoom
            center = target.center
            settleCamera()
            return
        }
        cameraMove = CameraMove(
            start: CACurrentMediaTime(), from: StarMapCamera(zoom: zoom, center: center), to: target, spring: spring
        )
        // Labels ride along and are placed again once the camera's there.
        needsRest = true
        kick()
    }

    /// The camera came to rest: labels are placed for it and VoiceOver's stars move to it.
    private func settleCamera() {
        rehover()
        relabel()
        refreshAccessibility()
        refreshNebulaScale()
        bump()
    }

    /// Pans by a screen distance (a drag, the scroll wheel, momentum).
    func pan(by delta: CGSize) {
        let next = clamped(MapPoint(x: center.x - delta.width / zoom, y: center.y - delta.height / zoom))
        guard next != center else { return }
        center = next
        isFitted = false
    }

    /// Zooms to `target` keeping the point under `anchor` where it is.
    func zoom(to target: Double, anchor: CGPoint) {
        let z = clampedZoom(target)
        let p = layoutPoint(anchor)
        let c = viewport.safeCenter
        zoom = z
        center = clamped(MapPoint(x: p.x - (anchor.x - c.x) / z, y: p.y - (anchor.y - c.y) / z))
        isFitted = false
    }

    // MARK: - Selection

    /// Selects a star (or clears the selection): it's ringed, its links and harmonic neighbours stay lit,
    /// everything else dims, and its nameplate shows.
    func select(_ id: String?) {
        let id = id.flatMap { indexByID[$0] == nil ? nil : $0 }
        guard id != selection else { return }
        selection = id
        // A nameplate docked across the sky goes with the selection; a new one reports where it docks.
        if id == nil { dockedNameplate = nil }
        if let id, let i = indexByID[id], looks[i].camelot != nil { hubStar = i }
        updateEmphasis()
        requestLitNebula()
        relabel()
    }

    /// The window's focus moved (Go to Song, Show on Map): its star is selected and comes to the middle.
    ///
    /// The focus restored at launch is different (docs/design/desk/2026-11-17-nebula-build.md, 3): the sky
    /// opens quiet at Fit, which already frames it, with nothing selected; one tap selects it.
    func focusChanged(to id: String?) {
        let isRestore = !hasSeenFocus && firstEntered.map { CACurrentMediaTime() - $0 < 3 } ?? true
        hasSeenFocus = true
        guard !isRestore else { return }
        guard let id, id != selection, indexByID[id] != nil else { return }
        select(id)
        // One rule for every arrival (usability-2, 2): the camera moves only as far as it must. Centring
        // here had run after Show in Star Map's own landing on iPhone and pushed the wheel off the screen.
        bringIntoView(id)
    }

    /// Show in Star Map and Go to Song (docs/design/usability-1.md, 3): any library song's star, selected with
    /// its nameplate, and the camera centred on it at the zoom it has. A star the sky hasn't placed yet (the
    /// sky still laying out, a Show that's changing to take it in, a library change on its way) is selected as
    /// soon as it's placed, and centred once the stars have stopped moving.
    func showStar(_ id: String) {
        pendingStar = id
        showPendingStar()
    }

    /// The star `showStar` asked for, until it's shown.
    @ObservationIgnored private var pendingStar: String?

    private func showPendingStar() {
        guard let id = pendingStar, isActive, isPlaced, indexByID[id] != nil, !viewport.isEmpty else { return }
        if selection != id { select(id) }
        // A glide or a morph moves the camera itself: centre once it has landed (`rest`).
        guard morph == nil else { return }
        pendingStar = nil
        bringIntoView(id)
    }

    /// Brings a star into comfortable view without moving the sky more than it must (usability-1 gate,
    /// should-fix 2): a star already clear of the edges, the nameplate's room and the view control isn't
    /// moved at all, only selected; one outside is panned just far enough in. Centring the whole way had
    /// pushed the wheel half off the screen.
    func bringIntoView(_ id: String) {
        guard isPlaced, let i = indexByID[id], i < positions.count, !viewport.isEmpty else { return }
        let point = screen(positions[i])
        let insets = viewport.insets
        let comfortable = CGRect(
            x: insets.leading + 56,
            y: insets.top + 120,
            width: viewport.size.width - insets.leading - insets.trailing - 112,
            height: viewport.size.height - insets.top - insets.bottom - 240
        )
        guard comfortable.width > 0, comfortable.height > 0 else { center(on: id); return }
        let inside = CGPoint(
            x: min(max(point.x, comfortable.minX), comfortable.maxX),
            y: min(max(point.y, comfortable.minY), comfortable.maxY)
        )
        let dx = point.x - inside.x, dy = point.y - inside.y
        guard abs(dx) > 0.5 || abs(dy) > 0.5 else { return }
        isFitted = false
        var target = center
        target.x += dx / zoom
        target.y += dy / zoom
        moveCamera(
            to: StarMapCamera(zoom: zoom, center: target),
            spring: Motion.systemReduceMotion ? nil : .init(duration: 0.5, bounce: 0.12)
        )
    }

    /// The window's focus has changed once already in this model's life (so the next change is the user's).
    @ObservationIgnored private var hasSeenFocus = false
    /// When the sky first showed.
    @ObservationIgnored private var firstEntered: CFTimeInterval?
    /// The sky was asked to show and hasn't drawn its stars yet: the "First draw" interval and when it began.
    @ObservationIgnored private var firstDraw: (state: OSSignpostIntervalState, start: CFTimeInterval)?

    /// Starts "First draw" when the sky is showing, has songs and has no stars placed: as it enters, or as
    /// the library arrives under it.
    private func beginFirstDraw() {
        guard firstDraw == nil, isActive, !songIDs.isEmpty, !isPlaced || looks.isEmpty else { return }
        firstDraw = (Self.signposter.beginInterval("First draw", id: Self.signposter.makeSignpostID()), CACurrentMediaTime())
    }

    /// Ends "First draw" once the frame that places the stars has gone to the screen: the main queue runs
    /// the block after this run loop's update and commit.
    private func endFirstDraw() {
        guard let firstDraw, !looks.isEmpty else { return }
        self.firstDraw = nil
        let count = looks.count
        DispatchQueue.main.async {
            Self.signposter.endInterval("First draw", firstDraw.state, "\(count) stars")
            let ms = Int((CACurrentMediaTime() - firstDraw.start) * 1000)
            Self.logger.notice("First draw: \(count) stars in \(ms) ms")
            #if DEBUG
            // Unbuffered, so a harness reading the log sees it at once.
            FileHandle.standardError.write(Data("STARMAP first draw: \(count) stars in \(ms) ms\n".utf8))
            #endif
        }
    }

    /// The selected star, for Show in Tree and Space. (`focus` is ignored: the Star Map's ring is its own
    /// selection now.)
    func ring(focus: String? = nil) -> String? {
        selection
    }

    /// The playing star, from the player: its ring is gold and its label always shows.
    func setPlaying(_ id: String?) {
        guard id != playing else { return }
        playing = id
        relabel()
        bump()
    }

    var playingIndex: Int? { playing.flatMap { indexByID[$0] } }

    /// Arrow keys: the selection goes to the nearest star that way, within 45°.
    func moveSelection(_ direction: NetworkNavigation.Direction) {
        pendingStar = nil
        guard isPlaced, !looks.isEmpty else { return }
        let stars = looks.indices.map { NetworkLayout.Star(id: looks[$0].id, position: positions[$0], links: looks[$0].links) }
        guard let from = selection else {
            select(readingRank.min { $0.value < $1.value }?.key)
            return
        }
        guard let next = NetworkNavigation.nearest(from: from, direction, among: stars) else { return }
        select(next)
        reveal(next)
    }

    /// Pans just enough to bring a star, and room for its label, into view.
    private func reveal(_ id: String) {
        guard let i = indexByID[id] else { return }
        let p = screen(positions[i])
        let visible = visibleRect.insetBy(dx: fitMargin + 60, dy: fitMargin + 30)
        guard !visible.contains(p) else { return }
        var dx = 0.0, dy = 0.0
        if p.x < visible.minX { dx = visible.minX - p.x }
        if p.x > visible.maxX { dx = visible.maxX - p.x }
        if p.y < visible.minY { dy = visible.minY - p.y }
        if p.y > visible.maxY { dy = visible.maxY - p.y }
        isFitted = false
        let target = clamped(MapPoint(x: center.x - dx / zoom, y: center.y - dy / zoom))
        moveCamera(to: StarMapCamera(zoom: zoom, center: target), spring: Motion.systemReduceMotion ? nil : .init(duration: 0.25, bounce: 0))
    }

    // MARK: - A route

    /// The card fits star centres into its band. Its zoom limits are relative to the chart's usual
    /// fit for these stops in the full portrait viewport. The camera draws at 1× in a virtual viewport
    /// and the caller scales the picture into the card, taking line widths, glints and labels with it; with
    /// `namesKeepSize` (the pair card) the names hold their 1x size below 1x (`CardCamera.frame`).
    func setStillRoute(
        _ ids: [String], in band: CGRect, showNames: Bool, zoomsOutFreely: Bool, namesKeepSize: Bool = false,
        nameLineLimit: Int? = NetworkLabels.cardLineLimit
    ) -> CGFloat {
        stillNameLineLimit = nameLineLimit
        route = ids
        routeIndices = ids.compactMap { indexByID[$0] }
        routeProgress = Double(max(0, routeIndices.count - 1))
        guard !routeIndices.isEmpty else {
            zoom = 1
            return 1
        }
        let scale = frameStill(
            routeIndices, named: showNames ? routeIndices : [], in: band, zoomsOutFreely: zoomsOutFreely,
            namesKeepSize: namesKeepSize
        )
        updateEmphasis(immediately: true)
        if showNames { relabel(immediately: true, routeOnly: true) }
        return scale
    }

    /// The week card's sky (docs/design/week-card.md, The map band): the whole library framed into `band` as Fit
    /// frames the sky, every star and line at 25%, the stars `lit` at full strength in their key colours, `hops`
    /// drawn whole as a lit path in their keys' colours over a lane, and the names of `named`'s stars only (the
    /// best new mix's two, or none), never smaller than at 1x: the whole library zooms out to about 0.6x, where they
    /// measured 7 pt on the card (the art director's gate, 2026-12-02), so they keep their size as a far pair card's
    /// do (`CardCamera.frame`'s `namesKeepSize`). It names them only when each name fits one line at full size; else
    /// neither, and the best-mix line under the band names both songs whole (docs/design/week-card.md, Names: at the
    /// whole library's zoom the two neighbours' long names stacked into one block of five or six lines across the
    /// week's bright stars). A still sky only, as `setStillRoute`.
    func setStillWeek(lit: Set<String>, hops: [(from: String, to: String)], named: [String], in band: CGRect) -> CGFloat {
        guard isStill else { return 1 }
        stillNameLineLimit = 1
        let oneLine = named.allSatisfy { id in
            guard let i = indexByID[id], let text = labelText(titles[looks[i].id] ?? "") else { return false }
            return text.lineCount == 1 && text.fontScale == 1
        }
        let named = oneLine ? named : []
        highlight = StillHighlight(
            lit: Set(lit.compactMap { indexByID[$0] }),
            hops: hops.compactMap { hop in
                guard let i = indexByID[hop.from], let j = indexByID[hop.to], i != j else { return nil }
                return StillHighlight.Hop(from: i, to: j)
            }
        )
        // The named stars stand as the route, so the labels pass names them first and only them. The highlight, not
        // the route, says what's lit and drawn (`updateEmphasis`, `scene`, `routeNebulaRecipe`).
        route = named
        routeIndices = named.compactMap { indexByID[$0] }
        routeProgress = Double(max(0, routeIndices.count - 1))
        guard !positions.isEmpty else {
            zoom = 1
            return 1
        }
        let scale = frameStill(
            Array(positions.indices), named: routeIndices, in: band, zoomsOutFreely: true, namesKeepSize: true
        )
        updateEmphasis(immediately: true)
        if routeIndices.count > 1 { relabel(immediately: true, routeOnly: true) }
        return scale
    }

    /// Frames the stars at `indices` into a card's `band`, with the names of the stars at `named` inside its
    /// margins (`CardCamera.frame`), and returns the picture's scale.
    private func frameStill(
        _ indices: [Int], named: [Int], in band: CGRect, zoomsOutFreely: Bool, namesKeepSize: Bool = false
    ) -> CGFloat {
        let box = Self.bounds(of: indices.map { positions[$0] })
        let cardSize = viewport.size
        let usual = NetworkCamera.fit(
            box, visible: MapSize(width: cardSize.width, height: cardSize.height), margin: fitMargin,
            maximumZoom: fitMaximumZoom
        ).zoom
        // The names' widths at 1x, measured at the chart's own size; the relabel that follows sets them at the
        // framing's.
        stillNameScale = 1
        let names = named.map { i in
            let text = labelText(titles[looks[i].id] ?? "")
            // A name of three lines or more reaches past the room the band's ends keep (`CardCamera.Name.reach`).
            let reach = (text?.lineCount ?? 0) > 2
                ? Double(text?.size.height ?? 0) + NetworkLabels.gap + looks[i].magnitude.coreDiameter / 2 * starScale
                : 0
            return CardCamera.Name(star: positions[i], width: Double(text?.size.width ?? 0), reach: reach)
        }
        let framing = CardCamera.frame(
            box: box, usual: usual, names: names,
            band: MapRect(x: band.minX, y: band.minY, width: band.width, height: band.height),
            margin: ShareCardLayout.margin, zoomsOutFreely: zoomsOutFreely, namesKeepSize: namesKeepSize
        )
        // Divided by below: never 0 or not a number, whatever the band (`CardCamera.smallestScale`).
        let scale = framing.scale.isFinite && framing.scale > 0 ? framing.scale : CardCamera.smallestScale
        stillNameScale = framing.nameScale
        stillLabelRows = (band.minY - CardCamera.nameSpill) / scale...(band.maxY + CardCamera.nameSpill) / scale
        viewport = MapViewport(size: CGSize(width: cardSize.width / scale, height: cardSize.height / scale))
        displayScale *= scale
        stillBaseZoom = usual
        zoom = 1
        center = MapPoint(
            x: framing.center.x - (band.midX / scale - viewport.safeCenter.x) / usual,
            y: framing.center.y - (band.midY / scale - viewport.safeCenter.y) / usual
        )
        return scale
    }

    /// Shows a route (song IDs in order), or clears it with nil or an empty list.
    /// Under Linked Songs, a route's unlinked stops join the chart as visitors while it shows (they glide in,
    /// and out again when it clears). Any selection clears, so no nameplate sits over the path.
    func setRoute(_ ids: [String]?) {
        let ids = ids ?? []
        guard ids != route else { return }
        // A path frames its stars where they'll stay.
        if ids.count > 1, beltRelease != nil { releaseBelt() }
        route = ids
        if ids.count > 1 { select(nil) }
        routeNeedsFraming = ids.count > 1
        // Visitors that aren't on the new route fade out first (0.25s); then the chart lets them go.
        let staying = Set(ids)
        let goingIndices = visitorIndices.filter { !staying.contains(looks[$0].id) }
        if !goingIndices.isEmpty, isPlaced, !reduceMotion {
            leaving = (Array(goingIndices), CACurrentMediaTime())
        } else {
            // Visitors join or leave the chart: a new layout, which frames the route once it's taken.
            update()
        }
        routeIndices = ids.compactMap { indexByID[$0] }
        requestLaneNebula()
        routeProgress = 0
        routeStart = routeIndices.count > 1 ? CACurrentMediaTime() + (Motion.systemReduceMotion ? 0 : 0.2) : nil
        #if DEBUG
        if routeStart != nil, Self.takeHopSeconds != nil { routeStart = CACurrentMediaTime() }
        #endif
        updateEmphasis()
        relabel()
        if routeNeedsFraming, routeIndices.count > 1, isPlaced, computedKey == wantedKey {
            routeNeedsFraming = false
            frameRoute()
        }
        kick()
    }

    /// Frames the route's stars, as Fit frames the sky.
    /// Inside the visible area less the shell's chrome, the arrangement control's height plus 16pt more, and
    /// the nameplate's when one shows (docs/design/desk/2026-11-17-nebula-build.md, 6), centred there.
    private func frameRoute() {
        let points = routeIndices.map { targets(for: arrangement)[$0] }
        let bounds = Self.bounds(of: points)
        var area = clearRect
        area.size.height -= 16
        if selection != nil { area.size.height -= Self.nameplateRoom }
        area.size.height = max(120, area.size.height)
        let placement = NetworkCamera.fit(
            bounds, visible: MapSize(width: area.width, height: area.height), margin: fitMargin + 24,
            maximumZoom: fitMaximumZoom
        )
        let z = clampedZoom(placement.zoom)
        let c = viewport.safeCenter
        let center = MapPoint(x: placement.center.x - (area.midX - c.x) / z, y: placement.center.y - (area.midY - c.y) / z)
        // On the Wheel, a route that would zoom less than half again past the dial's Fit keeps the whole dial:
        // cropping the instrument for a fifth more size pushes its far codes under the arrangement control.
        if arrangement == .wheel, z < fitCamera(for: .wheel).zoom * 1.5 {
            isFitted = true
            moveCamera(to: fitCamera(for: .wheel), spring: Motion.systemReduceMotion ? nil : .init(duration: 0.6, bounce: 0))
            return
        }
        isFitted = false
        moveCamera(
            to: StarMapCamera(zoom: z, center: center),
            spring: Motion.systemReduceMotion ? nil : .init(duration: 0.6, bounce: 0)
        )
    }

    /// Visitors fade out over 0.25s as their route clears; then the chart is laid out without them.
    private func stepLeaving(_ now: CFTimeInterval) -> Bool {
        guard let leaving else { return false }
        let t = (now - leaving.start) / 0.25
        for i in leaving.indices where i < appear.count { appear[i] = max(0, 1 - t) }
        guard t >= 1 else { return true }
        self.leaving = nil
        update()
        return true
    }

    /// Each hop draws on in 0.22s, one after another; Reduce Motion shows it whole.
    private func stepRoute(_ now: CFTimeInterval) -> Bool {
        guard let start = routeStart else { return false }
        let hops = Double(max(0, routeIndices.count - 1))
        guard !Motion.systemReduceMotion else {
            routeProgress = hops
            routeStart = nil
            return false
        }
        #if DEBUG
        let t = max(0, now - start) / (Self.takeHopSeconds ?? 0.22)
        #else
        let t = max(0, now - start) / 0.22
        #endif
        routeProgress = min(hops, t)
        if routeProgress >= hops {
            routeStart = nil
            return false
        }
        return true
    }

    #if DEBUG
    /// For the route take (video.md), the first hop starts on cue and every hop gets one beat.
    private static let takeHopSeconds: Double? = {
        guard let seconds = DebugFlags.double("StarhopRouteHopSeconds"), seconds.isFinite, seconds > 0 else { return nil }
        return seconds
    }()
    #endif

    // MARK: - Pins

    /// Tidy Up: every pin goes, and the forces lay the chart out again; the stars glide there.
    func tidyUp() {
        guard !pins.isEmpty else { return }
        pins = [:]
        hasPins = false
        if keepsPins { Self.clearPins() }
        wantedKey = nil
        update()
    }

    /// One set of pins for both Shows, since both lay the constellations out alike: Linked Songs' key, so the
    /// stars Nick placed there stay placed now that every song shows. (All Songs' old pins were for a chart
    /// whose forces held every song, and are let go.)
    private static let pinsKey = "starMap.pins.linked"

    /// Pins are kept per device, by song ID, in the chart's own axes (`NetworkLayout.compute`'s `pins`).
    private static func loadPins() -> [String: MapPoint] {
        guard let raw = UserDefaults.standard.dictionary(forKey: pinsKey) as? [String: [Double]] else { return [:] }
        return raw.compactMapValues { $0.count == 2 ? MapPoint(x: $0[0], y: $0[1]) : nil }
    }

    /// Saves one song's pin (nil lets it go) into what's stored, leaving every other song's as it is: each
    /// window has its own model, and saving a window's whole set had erased the stars another Mac window had
    /// placed since.
    private static func savePin(_ id: String, _ point: MapPoint?) {
        var raw = UserDefaults.standard.dictionary(forKey: pinsKey) as? [String: [Double]] ?? [:]
        raw[id] = point.map { [$0.x, $0.y] }
        UserDefaults.standard.set(raw, forKey: pinsKey)
    }

    /// Tidy Up: every pin goes, in every window.
    private static func clearPins() {
        UserDefaults.standard.removeObject(forKey: pinsKey)
    }

    /// A shared set's sky (the shared sheet, docs/design/share-links.md): every star held where the sender's card
    /// put it, as pins hold a dragged star, so the forces never move one. A still sky only; call it before it's
    /// placed.
    func setStillPlaces(_ places: [String: MapPoint]) {
        guard isStill else { return }
        pins = places
        hasPins = !places.isEmpty
    }

    /// Moves a pin with its song when the song is re-keyed, and with `takingOthers`, first takes in the pins
    /// other windows saved since (a window's own are saved as it drops them). True if the pins changed.
    @discardableResult
    private func refreshPins(takingOthers: Bool) -> Bool {
        guard !isStill else { return false }
        var latest = takingOthers && keepsPins ? Self.loadPins() : pins
        for (id, point) in latest where songs[id] == nil {
            let moved = aliases.resolve(id)
            guard moved != id, songs[moved] != nil, latest[moved] == nil else { continue }
            latest[moved] = point
            latest[id] = nil
            if keepsPins {
                Self.savePin(moved, point)
                Self.savePin(id, nil)
            }
        }
        guard latest != pins else { return false }
        pins = latest
        hasPins = !pins.isEmpty
        return true
    }

    // MARK: - Emphasis

    /// Sets what selection, hover, a press and a drag light and dim (docs/design/star-map.md, Selecting
    /// lights the way): the values ease there over about 0.25s.
    func updateEmphasis(immediately: Bool = false) {
        let n = looks.count
        guard n > 0, starAlphaTarget.count == n else { return }
        let sel = selection.flatMap { indexByID[$0] }
        let hov = hovered.flatMap { indexByID[$0] }
        let prs = pressed.flatMap { indexByID[$0] }
        let drg = dragged.flatMap { indexByID[$0] }
        var linked: Set<Int> = []
        var harmonic: Set<CamelotKey> = []
        if let sel {
            for l in linesOfStar[sel] {
                linked.insert(lines[l].from)
                linked.insert(lines[l].to)
            }
            if let key = looks[sel].key {
                harmonic = Set(Camelot.compatibleKeys(key).prefix(4).map { Camelot.toCamelot($0.key) })
            }
        }
        let onRoute = Set(routeIndices.count > 1 ? routeIndices : [])
        for i in 0..<n {
            if let highlight {
                // The week card: the week's stars lit, the rest of the sky at a quarter.
                starAlphaTarget[i] = highlight.lit.contains(i) ? 1 : StillHighlight.dim
            } else if !onRoute.isEmpty {
                // A route: its stars lit, the rest dim.
                starAlphaTarget[i] = onRoute.contains(i) ? 1 : 0.3
            } else if let sel {
                if i == sel || linked.contains(i) {
                    starAlphaTarget[i] = 1
                } else if let c = looks[i].camelot, harmonic.contains(c) {
                    starAlphaTarget[i] = 0.8
                } else {
                    starAlphaTarget[i] = 0.4
                }
            } else {
                starAlphaTarget[i] = 1
            }
            glowTarget[i] = i == drg ? 1.5 : (i == hov ? 1.4 : 1)
            scaleTarget[i] = i == drg ? 1.25 : (i == prs ? 0.92 : 1)
            // The week card's named stars stand as its route only for their names: no glints of their own.
            let routeGlints = highlight == nil && onRoute.contains(i)
            spikesTarget[i] = looks[i].magnitude.hasSpikes || i == sel || i == drg || routeGlints ? 1 : 0
            ringSelectedTarget[i] = i == sel ? 1 : 0
            ringHoverTarget[i] = (i == hov || i == prs) && i != sel ? 1 : 0
        }
        let lit = Set([hov, prs, drg].compactMap { $0 })
        for (l, line) in lines.enumerated() {
            let rest = highContrast ? 1 : line.restOpacity
            let touchesLit = lit.contains(line.from) || lit.contains(line.to)
            if highlight != nil {
                // The week card: every line at a quarter; the week's hops draw whole over theirs.
                lineAlphaTarget[l] = rest * StillHighlight.dim
            } else if !onRoute.isEmpty {
                // The route draws its own path over the lines.
                lineAlphaTarget[l] = touchesLit ? 0.6 : 0.12
            } else if let sel {
                let touchesSelected = line.from == sel || line.to == sel
                lineAlphaTarget[l] = touchesSelected || touchesLit ? 0.9 : 0.2
            } else {
                lineAlphaTarget[l] = touchesLit ? max(0.9, rest) : rest
            }
        }
        // Increase Contrast draws the Wheel as thin key-colour arcs (no nebulae): 60%, the selected key's at
        // 100% and its harmonic neighbours' at 80%. (The nebulae light up through their own overlay.)
        for (k, key) in CamelotKey.all.enumerated() {
            var value = 0.6
            if let sel, let c = looks[sel].camelot {
                if key == c {
                    value = 1
                } else if harmonic.contains(key) {
                    value = 0.8
                }
            }
            cellAlphaTarget[k] = value
        }
        hubAlphaTarget = sel.map { looks[$0].camelot != nil ? 1 : 0 } ?? 0
        if immediately || reduceMotion {
            starAlpha = starAlphaTarget
            glow = glowTarget
            spikes = spikesTarget
            ringSelected = ringSelectedTarget
            ringHover = ringHoverTarget
            lineAlpha = lineAlphaTarget
            cellAlpha = cellAlphaTarget
            hubAlpha = hubAlphaTarget
            if immediately {
                scale = scaleTarget
                scaleVelocity = Array(repeating: 0, count: n)
            }
            bump()
        }
        kick()
    }

    // MARK: - Labels

    /// The labels' point size, from the canvas's Dynamic Type: `.caption2` to twice its default
    /// (`NetworkLabels.fontSize(scaled:)`; docs/design/map-larger-text.md). The Wheel's codes grow with them, and
    /// the dial makes room for them.
    func setLabelFontSize(_ size: CGFloat) {
        guard size != labelFontSize else { return }
        let codesGrow = NetworkLabels.growth(fontSize: Double(size)) != codeScale
        labelFontSize = size
        labelTexts = [:]
        if codesGrow, isPlaced {
            viewportChanged()
        } else {
            relabel()
        }
    }

    /// How much the names, and the Wheel's codes with them, have grown from the default size: 1 to 2.
    var codeScale: Double { NetworkLabels.growth(fontSize: Double(labelFontSize)) }

    /// How far outside the rim the B codes' middles sit, on screen.
    var codeOffset: Double { WheelLayout.outerCodeOffset * codeScale }

    /// A code's size on screen: 28 by 16 at the default size, grown with the codes.
    var codeSize: CGSize { CGSize(width: 28 * codeScale, height: 16 * codeScale) }

    /// The hub's tempo point size (`.footnote`, from the canvas's Dynamic Type): 13 at the default size.
    @ObservationIgnored private(set) var hubTempoFontSize: CGFloat = 13

    /// The hub's tempo grew or shrank: the names are placed again round the readout.
    func setHubTempoFontSize(_ size: CGFloat) {
        guard size != hubTempoFontSize else { return }
        hubTempoFontSize = size
        relabel()
    }

    /// How far the hub's tempo sits below its usual place at accessibility sizes, so that as it grows with the
    /// type its top stays where it was, under the key code, rather than climbing into it; 0 at other sizes.
    var hubTempoDrop: Double { accessibilitySize ? max(0, Double(hubTempoFontSize) - 13) * 0.6 : 0 }

    /// The hub's readout as drawn (`StarMapRenderer`), from the dial's centre: the key code at 28pt centred 8pt
    /// above it, and the tempo under it, grown with the type.
    var hubReadout: CGRect {
        let code = CGRect(x: -32, y: -26, width: 64, height: 36)
        let t = Double(hubTempoFontSize)
        let middle = 16 + hubTempoDrop
        return code.union(CGRect(x: -1.1 * t, y: middle - 0.62 * t, width: 2.2 * t, height: 1.24 * t))
    }

    /// Places labels for the chart as it stands (docs/design/star-map.md, Labels): the selected, playing,
    /// hovered and dragged stars always, then the selection's linked stars and harmonic neighbours, then
    /// the most linked; each only where it fits, inside the visible area. In Constellations a label goes
    /// under its star or over it; in the Wheel outward along its radius first, clear of the codes.
    /// Changed labels fade. Waits while anything moves; the rest step calls it again.
    func relabel(immediately: Bool = false, routeOnly: Bool = false) {
        guard !isStill || routeOnly else { return }
        guard isPlaced, !looks.isEmpty else { return }
        if !immediately, isRelocating {
            needsRest = true
            return
        }
        let n = looks.count
        let o = origin
        let projectedZoom = projectionZoom
        let cores = positions.map { MapPoint(x: o.x + $0.x * projectedZoom, y: o.y + $0.y * projectedZoom) }
        let radii = (0..<n).map { looks[$0].magnitude.coreDiameter / 2 * starScale }
        // A ringed star's label clears its ring (core + 6) by 4pt, not just its core
        // (docs/design/desk/2026-11-17-nebula-build.md, 5).
        let ringed = Set([selection, playing].compactMap { $0.flatMap { indexByID[$0] } })
        let labelRadii = (0..<n).map { ringed.contains($0) ? radii[$0] + 6 + 4.5 - NetworkLabels.gap : radii[$0] }
        let forcedIDs = [selection, playing, hovered, dragged].compactMap { $0 }
        // A route's stars are all named.
        let forced = Set(forcedIDs.compactMap { indexByID[$0] }).union(routeIndices.count > 1 ? routeIndices : [])
        var priority: Set<Int> = []
        if let sel = selection.flatMap({ indexByID[$0] }) {
            for l in linesOfStar[sel] {
                priority.insert(lines[l].from)
                priority.insert(lines[l].to)
            }
            if let key = looks[sel].key {
                let harmonic = Set(Camelot.compatibleKeys(key).prefix(4).map { Camelot.toCamelot($0.key) })
                for i in 0..<n where looks[i].camelot.map(harmonic.contains) == true { priority.insert(i) }
            }
        }
        let ranks = titleRank.count == n ? titleRank : Array(0..<n)
        let order = (0..<n).sorted { a, b in
            let pa = priority.contains(a), pb = priority.contains(b)
            if pa != pb { return pa }
            if looks[a].links != looks[b].links { return looks[a].links > looks[b].links }
            return ranks[a] < ranks[b]
        }
        // Each star's name as set: nil for one that won't go in two lines, which isn't drawn.
        var texts: [Int: LabelText?] = [:]
        func text(_ i: Int) -> LabelText? {
            if let known = texts[i] { return known }
            let text = labelText(titles[looks[i].id] ?? "")
            texts[i] = .some(text)
            return text
        }
        let maximum = labelMaximumWidth
        var spots: [[NetworkLabels.Spot]] = []
        var obstacles: [MapRect] = []
        // The Wheel's ring of key codes: obstacles that a forced name keeps clear of at every size, as the readout is
        // at accessibility sizes (`NetworkLabels.place`; docs/design/map-larger-text.md, fix 3: "9BGlasshouse").
        var codes: [MapRect] = []
        // Each star's lines as drawn, in Constellations (the side a label tries first, and where a route word
        // may go).
        var curves = Array(repeating: [[MapPoint]](), count: n)
        // The route's own lines, hop by hop, in Constellations.
        var routeCurves: [[MapPoint]] = []
        if arrangement == .wheel, let wheel {
            let dial = MapPoint(x: o.x, y: o.y)
            // Unlinked stars are named once zoomed in past Fit, or selected, hovered or playing
            // (docs/design/usability-1.md, 2); closer with bigger names (docs/design/map-larger-text.md).
            let namesUnlinked = zoom >= NetworkLabels.wheelUnlinkedMinimumZoom(
                fit: fitCamera(for: .wheel).zoom, fontSize: Double(labelFontSize)
            )
            // Near 12 and 6 o'clock names stay inside the rim, out of the codes' row.
            let rim = wheel.radius * WheelLayout.rimRadius * zoom
            spots = (0..<n).map { i in
                if looks[i].links == 0, !namesUnlinked, !forced.contains(i) { return [] }
                guard let text = text(i) else { return [] }
                return NetworkLabels.wheelSpots(
                    center: cores[i], dialCenter: dial, coreRadius: labelRadii[i],
                    size: MapSize(width: text.size.width, height: text.size.height), rim: rim,
                    mayCross: forced.contains(i), maximum: maximum, twoLines: text.isTwoLines
                )
            }
            // The "No key yet" caption, while it shows.
            if let c = captionOnScreen {
                obstacles.append(MapRect(
                    x: c.x - captionSize.width / 2 - 2, y: c.y - captionSize.height / 2 - 2,
                    width: captionSize.width + 4, height: captionSize.height + 4
                ))
            }
            let r = wheel.radius * zoom
            // The hub's readout, while it shows: labels keep 6pt from it (the placer's 4, plus 2 here). At
            // accessibility sizes it's the readout as drawn (`hubReadout`, its tempo grown) and 8pt: the box made for
            // small names left a big selected one no room beside its star, and it ran into "124".
            if hubAlphaTarget > 0 {
                let r = accessibilitySize
                    ? hubReadout.offsetBy(dx: dial.x, dy: dial.y).insetBy(dx: -4, dy: -4)
                    : CGRect(x: dial.x - 62, y: dial.y - 34, width: 124, height: 80)
                obstacles.append(MapRect(x: r.minX, y: r.minY, width: r.width, height: r.height))
            }
            for key in CamelotKey.all where key.letter == .b || showsInnerCodes {
                let a = WheelLayout.angle(of: key.number)
                let d = key.letter == .b
                    ? r * WheelLayout.rimRadius + codeOffset
                    : r * Self.innerCodeRadius
                let p = WheelLayout.point(angle: a, radius: d)
                codes.append(NetworkLabels.codeObstacle(
                    center: MapPoint(x: dial.x + p.x, y: dial.y + p.y),
                    size: MapSize(width: codeSize.width, height: codeSize.height)
                ))
            }
        } else {
            let hops = Set(zip(routeIndices, routeIndices.dropFirst()).map { min($0, $1) * n + max($0, $1) })
            for line in lines {
                let a = cores[line.from], b = cores[line.to]
                let points = StarMapGeometry.constellationCurve(a: a, b: b, ra: radii[line.from], rb: radii[line.to])
                    .map { $0.points(segments: 12) } ?? []
                curves[line.from].append(points)
                curves[line.to].append(points)
                if hops.contains(min(line.from, line.to) * n + max(line.from, line.to)) { routeCurves.append(points) }
            }
            // Unlinked stars (All Songs) are named from zoom 1 up, unless forced; closer with bigger names.
            let unlinkedZoom = NetworkLabels.unlinkedMinimumZoom(fontSize: Double(labelFontSize))
            spots = (0..<n).map { i in
                if routeOnly, !forced.contains(i) { return [] }
                if looks[i].links == 0, zoom < unlinkedZoom, !forced.contains(i) { return [] }
                guard let text = text(i) else { return [] }
                return NetworkLabels.constellationSpots(
                    center: cores[i], coreRadius: labelRadii[i],
                    size: MapSize(width: text.size.width, height: text.size.height), curves: curves[i], maximum: maximum
                )
            }
        }
        // At accessibility sizes a forced name with none of its usual spots clear may move off them to the nearest
        // room, up to half its width across and its height up or down, so it stays by its star
        // (`NetworkLabels.nearbySpots`; `place` tries the usual spots first).
        if accessibilitySize {
            for i in forced where i < spots.count {
                guard let first = spots[i].first else { continue }
                spots[i] += NetworkLabels.nearbySpots(
                    Array(spots[i].prefix(3)), across: first.rect.width / 2, down: first.rect.height
                )
            }
        }
        // The nameplate docked across the sky (iPhone at accessibility sizes): names keep out from under it.
        if let card = dockedNameplate {
            obstacles.append(MapRect(x: card.minX, y: card.minY, width: card.width, height: card.height))
        }
        var v = visibleRect
        // At accessibility sizes the iPhone's names keep above its floating chrome too (the view control, and the
        // lines over it while they show): a big name had sat under Keys and Links (docs/design/map-larger-text.md).
        if accessibilitySize, device == .phone { v.size.height = max(1, min(v.maxY, clearRect.maxY) - v.minY) }
        v = v.insetBy(dx: 4, dy: 4)
        // On a card, the band and a little over and under it: a tall name goes over its star rather than down into the
        // verdict or the list (docs/design/pair-card.md, When a name won't fit).
        if let rows = stillLabelRows {
            v = CGRect(x: v.minX, y: rows.lowerBound, width: v.width, height: rows.upperBound - rows.lowerBound)
        }
        let bounds = MapRect(x: v.minX, y: v.minY, width: v.width, height: v.height)
        // A route's labels go first, and everything else keeps clear of them (8pt) and of the route's stars
        // (10pt), so a route never runs into its neighbours' names.
        var placed: [Int: NetworkLabels.Spot] = [:]
        let routeSet = Set(routeIndices.count > 1 ? routeIndices : [])
        var wordSpots: [String: CGRect] = [:]
        if !routeSet.isEmpty {
            if routeLabelsSlide, arrangement != .wheel {
                for i in routeIndices where !spots[i].isEmpty {
                    spots[i] = NetworkLabels.slidingSpots(spots[i], center: cores[i], curves: curves[i])
                }
            }
            // In route order, so where two would run together the later one takes its star's other side.
            placed = NetworkLabels.place(
                spots: spots, cores: cores, coreRadii: radii, order: routeIndices, forced: routeSet, obstacles: obstacles,
                codes: codes, bounds: bounds, clearance: labelClearance, forcedKeepsClear: accessibilitySize
            )
            // The route's words (onboarding's Now and Request), each on the far side of its star from its label.
            var taken = routeIndices.compactMap { placed[$0]?.rect }
            for i in routeIndices {
                let id = looks[i].id
                guard wordSpots[id] == nil, let word = routeWords[id] else { continue }
                let size = routeWordSize(word)
                let options = NetworkLabels.farSideSpots(
                    center: cores[i], coreRadius: labelRadii[i], size: MapSize(width: size.width, height: size.height),
                    label: placed[i]?.rect
                )
                guard let spot = NetworkLabels.placeWord(
                    options, star: i, cores: cores, coreRadii: radii, curves: curves[i],
                    placed: taken.filter { $0 != placed[i]?.rect }, label: placed[i]?.rect, obstacles: obstacles + codes,
                    bounds: bounds, clearance: labelClearance
                ) else { continue }
                taken.append(spot.rect)
                wordSpots[id] = CGRect(
                    x: spot.rect.minX - cores[i].x, y: spot.rect.minY - cores[i].y, width: spot.rect.width, height: spot.rect.height
                )
            }
            for rect in taken { obstacles.append(rect.outset(by: 8)) }
            for i in routeSet {
                let reach = radii[i] + 10
                obstacles.append(MapRect(x: cores[i].x - reach, y: cores[i].y - reach, width: 2 * reach, height: 2 * reach))
            }
            // In onboarding's sky the other names keep off the route's lines too.
            if routeLabelsSlide, !routeCurves.isEmpty {
                for j in spots.indices where !routeSet.contains(j) {
                    spots[j] = spots[j].filter { spot in !routeCurves.contains { NetworkLabels.crosses($0, spot.rect.outset(by: 2)) } }
                }
            }
        }
        routeWordSpots = wordSpots
        // Showcase nameplates (onboarding). A star whose plate finds room gives its label up, so the plate never
        // sits over the label it replaces; one whose plate finds none keeps its label. Held beside their stars
        // (`plateReach`), the plates go first and the labels keep clear of them; free to go anywhere, they go
        // last, into the room the labels leave.
        var plates: [String: CGRect] = [:]
        var platedFirst: Set<Int> = []
        if plateReach != nil {
            plates = placePlates(cores: cores, radii: radii, labels: [], obstacles: obstacles + codes)
            for (id, spot) in plates {
                guard let i = indexByID[id] else { continue }
                platedFirst.insert(i)
                let rect = spot.offsetBy(dx: cores[i].x, dy: cores[i].y)
                obstacles.append(MapRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height).outset(by: 4))
            }
        }
        if !routeOnly {
            let rest = NetworkLabels.place(
                spots: spots.enumerated().map { routeSet.contains($0.offset) || platedFirst.contains($0.offset) ? [] : $0.element },
                cores: cores, coreRadii: radii, order: order.filter { !routeSet.contains($0) }, forced: forced.subtracting(routeSet),
                obstacles: obstacles, codes: codes, bounds: bounds, clearance: labelClearance,
                forcedKeepsClear: accessibilitySize
            )
            placed.merge(rest) { first, _ in first }
        }
        if plateReach == nil {
            let platedIndices = Set(plated.compactMap { indexByID[$0] })
            let labelRects = placed.filter { !platedIndices.contains($0.key) }.map { $0.value.rect }
            plates = placePlates(cores: cores, radii: radii, labels: labelRects, obstacles: obstacles + codes)
        }
        plateSpots = plates
        // A plate that finds room starts unseen and comes in as its label goes; one that loses its room goes at
        // once, as its view does.
        for id in plates.keys where plateAlpha[id] == nil { plateAlpha[id] = 0 }
        for id in Array(plateAlpha.keys) where plates[id] == nil { plateAlpha[id] = nil }
        plateTarget = plates.mapValues { _ in 1 }
        for id in plated where plates[id] != nil {
            if let i = indexByID[id] { placed[i] = nil }
        }
        // New spots fade in; gone ones fade out where they were.
        for (i, spot) in placed {
            let s = LabelSpot(
                offset: CGPoint(x: spot.rect.minX - cores[i].x, y: spot.rect.minY - cores[i].y),
                size: CGSize(width: spot.rect.width, height: spot.rect.height), alignment: spot.alignment,
                text: texts[i].flatMap { $0?.text }, fontScale: texts[i].flatMap { $0?.fontScale } ?? 1
            )
            if labelSpots[i] == nil { labelAlpha[i] = 0 }
            labelSpots[i] = s
            labelTarget[i] = 1
        }
        for i in labelSpots.keys where placed[i] == nil {
            labelTarget[i] = 0
        }
        if reduceMotion {
            for (i, t) in labelTarget { labelAlpha[i] = t }
            for (id, t) in plateTarget { plateAlpha[id] = t }
        }
        // VoiceOver's elements grow to hold the labels as they now sit.
        refreshAccessibility()
        kick()
        bump()
    }

    /// Where each plated star's nameplate goes, in `plated`'s order, as a rect relative to its star: the nearest
    /// room that covers no star, label, code or earlier plate, preferring the star's outer side (away from the
    /// middle of the sky), inside the sky with its reserve. With `plateReach`, only room that near the star, or
    /// with `platesOutward`, straight out past its code. A plate with no room has no spot.
    private func placePlates(cores: [MapPoint], radii: [Double], labels: [MapRect], obstacles: [MapRect]) -> [String: CGRect] {
        guard !plated.isEmpty else { return [:] }
        var roomy = clearRect
        roomy.origin.y -= showcaseReserve.top
        roomy.size.height += showcaseReserve.top + showcaseReserve.bottom
        roomy = roomy.insetBy(dx: 8, dy: 8)
        let middle = CGPoint(x: origin.x, y: origin.y)
        func rect(_ r: MapRect) -> CGRect { CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height) }
        var avoid = cores.map { CGRect(x: $0.x - 12, y: $0.y - 12, width: 24, height: 24) }
        avoid += labels.map { rect($0).insetBy(dx: -14, dy: -18) }
        // The codes, and the hub's readout and the caption where they show, a little taller.
        avoid += obstacles.map { rect($0).insetBy(dx: 0, dy: -3) }
        var placed: [CGRect] = []
        var spots: [String: CGRect] = [:]
        for id in plated {
            guard let i = indexByID[id], i < cores.count else { continue }
            let star = CGPoint(x: cores[i].x, y: cores[i].y)
            let size = plateSizes[id] ?? Self.plateEstimate
            let reach = plateReach.map { CGFloat(radii[i]) + $0 }
            let avoiding = avoid + placed.map { $0.insetBy(dx: -6, dy: -6) }
            var room = clearPlateRoom(size: size, star: star, reach: reach, middle: middle, within: roomy, avoiding: avoiding)
            if room == nil, platesOutward, let plateReach, let code = ownCodeRect(of: i) {
                room = outwardPlateRoom(
                    size: size, star: star, starRadius: CGFloat(radii[i]), code: code, reach: plateReach,
                    dial: middle, within: roomy, avoiding: avoiding
                )
            }
            guard let room else { continue }
            placed.append(room)
            spots[id] = room.offsetBy(dx: -star.x, dy: -star.y)
        }
        return spots
    }

    /// Where star `i`'s own code is drawn on screen in the Wheel: its key's code outside the rim (the outer
    /// ring's) or inside the inner ring (the inner ring's, where those show). Nil outside the Wheel, or for a
    /// star with no key or whose code isn't drawn.
    private func ownCodeRect(of i: Int) -> CGRect? {
        guard arrangement == .wheel, let wheel, i < looks.count, let key = looks[i].camelot else { return nil }
        guard key.letter == .b || showsInnerCodes else { return nil }
        let r = wheel.radius * zoom
        let d = key.letter == .b ? r * WheelLayout.rimRadius + codeOffset : r * Self.innerCodeRadius
        let p = WheelLayout.point(angle: WheelLayout.angle(of: key.number), radius: d)
        let o = origin
        return CGRect(
            x: o.x + p.x - codeSize.width / 2, y: o.y + p.y - codeSize.height / 2,
            width: codeSize.width, height: codeSize.height
        )
    }

    /// A plate straight out from the dial's centre past `code` (`platesOutward`): the nearest rect of `size` that
    /// the line from `dial` through the code's centre runs through, wholly beyond the code and the star along
    /// that line, its nearest edge within `reach` of the code, inside `visible` and meeting none of `avoid`.
    /// Costs its middle's distance off the line, then its distance from the code. Nil if none fits.
    private func outwardPlateRoom(
        size: CGSize, star: CGPoint, starRadius: CGFloat, code: CGRect, reach: CGFloat, dial: CGPoint,
        within visible: CGRect, avoiding avoid: [CGRect]
    ) -> CGRect? {
        let toCode = CGPoint(x: code.midX - dial.x, y: code.midY - dial.y)
        let length = hypot(toCode.x, toCode.y)
        guard length > 1 else { return nil }
        // Along the line (out) and across it.
        let out = CGPoint(x: toCode.x / length, y: toCode.y / length)
        let across = CGPoint(x: -out.y, y: out.x)
        func along(_ p: CGPoint) -> CGFloat { (p.x - dial.x) * out.x + (p.y - dial.y) * out.y }
        func side(_ p: CGPoint) -> CGFloat { (p.x - dial.x) * across.x + (p.y - dial.y) * across.y }
        func corners(_ r: CGRect) -> [CGPoint] {
            [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)]
        }
        // Wholly past the code and the star.
        let beyond = max(corners(code).map(along).max() ?? 0, along(star) + starRadius)
        let minX = max(visible.minX, code.minX - reach - size.width), maxX = min(visible.maxX - size.width, code.maxX + reach)
        let minY = max(visible.minY, code.minY - reach - size.height), maxY = min(visible.maxY - size.height, code.maxY + reach)
        guard minX <= maxX, minY <= maxY else { return nil }
        var best: (rect: CGRect, cost: Double)?
        var y = minY
        while y <= maxY {
            var x = minX
            while x <= maxX {
                let rect = CGRect(x: x, y: y, width: size.width, height: size.height)
                let points = corners(rect)
                let sides = points.map(side)
                let dx = max(rect.minX - code.maxX, 0, code.minX - rect.maxX)
                let dy = max(rect.minY - code.maxY, 0, code.minY - rect.maxY)
                let gap = hypot(dx, dy)
                if gap <= reach, (points.map(along).min() ?? 0) >= beyond,
                   (sides.min() ?? 0) <= 0, (sides.max() ?? 0) >= 0,
                   !avoid.contains(where: { $0.intersects(rect) }) {
                    let cost = abs(side(CGPoint(x: rect.midX, y: rect.midY))) + gap
                    if best == nil || cost < best!.cost { best = (rect, cost) }
                }
                x += 2
            }
            y += 2
        }
        return best?.rect
    }

    /// The nearest rect of `size` to `star` inside `visible` that meets none of `avoid`, costing the vertical
    /// distance half again (a plate sits beside its star rather than above or below) and the star's inner side
    /// (towards `middle`) 80pt more. With `reach`, only rects whose nearest edge is that close to the star.
    private func clearPlateRoom(
        size: CGSize, star: CGPoint, reach: CGFloat?, middle: CGPoint, within visible: CGRect, avoiding avoid: [CGRect]
    ) -> CGRect? {
        var minX = visible.minX, maxX = visible.maxX - size.width
        var minY = visible.minY, maxY = visible.maxY - size.height
        if let reach {
            minX = max(minX, star.x - reach - size.width)
            maxX = min(maxX, star.x + reach)
            minY = max(minY, star.y - reach - size.height)
            maxY = min(maxY, star.y + reach)
        }
        // A fine grid (a coarser one in a big sky with no reach), swept a row at a time: each row's blocked
        // stretches are worked out once, so a place costs no more than a step along them. It runs in every
        // `relabel`, which the Dynamic Type audit (and a type size change) calls once a plate per size.
        let step = reach == nil && visible.width * visible.height > 300_000 ? 6.0 : 4.0
        let starRadius = hypot(star.x - middle.x, star.y - middle.y)
        var best: (rect: CGRect, cost: Double)?
        var blocked: [(lo: CGFloat, hi: CGFloat)] = []
        var y = minY
        while y <= maxY {
            // The plate at x meets a rect this row crosses while x is inside (minX − width, maxX): open, as
            // `CGRect.intersects` lets edges touch.
            blocked.removeAll(keepingCapacity: true)
            for a in avoid where a.minY < y + size.height && y < a.maxY {
                blocked.append((a.minX - size.width, a.maxX))
            }
            blocked.sort { $0.lo < $1.lo }
            var merged: [(lo: CGFloat, hi: CGFloat)] = []
            for b in blocked {
                if let last = merged.last, b.lo < last.hi {
                    merged[merged.count - 1].hi = max(last.hi, b.hi)
                } else {
                    merged.append(b)
                }
            }
            var next = 0
            var x = minX
            while x <= maxX {
                while next < merged.count, merged[next].hi <= x { next += 1 }
                if next == merged.count || x <= merged[next].lo {
                    let rect = CGRect(x: x, y: y, width: size.width, height: size.height)
                    let dx = max(rect.minX - star.x, 0, star.x - rect.maxX)
                    let dy = max(rect.minY - star.y, 0, star.y - rect.maxY)
                    if reach.map({ hypot(dx, dy) <= $0 }) ?? true {
                        var cost = hypot(dx, dy * 1.5)
                        if hypot(rect.midX - middle.x, rect.midY - middle.y) < starRadius { cost += 80 }
                        if best == nil || cost < best!.cost { best = (rect, cost) }
                    }
                }
                x += step
            }
            y += step
        }
        return best?.rect
    }

    /// The camera or the stars are moving somewhere new: labels wait for them to stop. Fading and easing
    /// alone don't count.
    private var isRelocating: Bool {
        cameraMove != nil || momentum != nil || morph != nil || pluck != nil || sim != nil || pinchStart != nil
            || arrival != nil
    }

    /// While the stars fly somewhere new (a morph or a glide), labels fade out; they're placed again at
    /// rest.
    private func hideLabelsWhileMoving() {
        for i in labelSpots.keys { labelTarget[i] = 0 }
        needsRest = true
    }

    /// The widest a name is drawn now: 120pt in Constellations and 96 in the Wheel at the default size, wider
    /// for bigger names (docs/design/map-larger-text.md).
    private var labelMaximumWidth: Double {
        let size = Double(labelFontSize)
        let width = arrangement == .wheel
            ? NetworkLabels.wheelMaximumWidth(fontSize: size)
            : NetworkLabels.maximumWidth(fontSize: size, mapWidth: Double(visibleRect.width))
        return width * Double(stillNameScale)
    }

    /// A title's label on screen, at the widest a name is drawn now (`labelMaximumWidth`). At the default size:
    /// as wide as it's drawn (at most 120pt, or 96 in the Wheel; a longer one is cut by its `Text`) and one line
    /// tall, as always. Grown: whole on one line, or broken between words onto two, never cut; nil when it won't go
    /// in two, and the star goes unnamed (docs/design/map-larger-text.md, Two lines before none).
    ///
    /// On a card's still sky, at any size: up to three lines, a word wider than its line at 85% and broken between
    /// its characters if it must, never cut; nil past three lines, except on the pair card, where it takes as many as
    /// it needs (`stillNameLineLimit`; docs/design/pair-card.md, When a name won't fit). A card is a picture for other
    /// people, with no nameplate to finish a cut name: the week card's sky read "Tidewater (Extende…" (the art
    /// director's gate, 2026-12-02), and two long remixes left the pair card naming neither song (the lead's review).
    func labelText(_ title: String) -> LabelText? {
        let maximum = labelMaximumWidth
        let key = LabelTextKey(
            title: title, maximum: maximum, fontSize: labelFontSize * stillNameScale,
            lineLimit: isStill ? stillNameLineLimit : nil
        )
        if let known = labelTexts[key] { return known }
        let font = StarMapFont.systemFont(ofSize: labelFontSize * stillNameScale, weight: .medium)
        func width(_ string: String, in font: Any) -> Double {
            let width = NSAttributedString(string: string, attributes: [.font: font])
                .boundingRect(
                    with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin], context: nil
                )
                .width
            // As drawn, with a point to spare.
            return Double(ceil(width) + 1)
        }
        func measure(_ string: String) -> Double { width(string, in: font) }
        let lineHeight = ceil(StarMapFont.lineHeight(font))
        let text: LabelText?
        if Double(labelFontSize) <= NetworkLabels.defaultFontSize, !isStill {
            text = LabelText(
                size: CGSize(width: min(measure(title), maximum), height: lineHeight), text: nil, isTwoLines: false
            )
        } else if isStill {
            // The 85% type, measured as it's drawn, made once.
            let small = StarMapFont.systemFont(
                ofSize: labelFontSize * stillNameScale * NetworkLabels.cardWordScale, weight: .medium
            )
            let set = NetworkLabels.cardLines(title, width: maximum, limit: stillNameLineLimit) { string, scale in
                scale < 1 ? width(string, in: small) : measure(string)
            }
            text = set.map { set in
                let setFont = set.scale < 1 ? small : font
                let lines = set.lines.count
                let height = lines > 1 ? ceil(Double(lines) * StarMapFont.lineHeight(setFont)) : ceil(StarMapFont.lineHeight(setFont))
                return LabelText(
                    size: CGSize(width: set.width, height: height), text: set.lines.joined(separator: "\n"),
                    isTwoLines: lines > 1, fontScale: CGFloat(set.scale), lineCount: lines
                )
            }
        } else if let set = NetworkLabels.lines(title, width: maximum, measure: measure) {
            let isTwoLines = set.lines.count > 1
            let height = isTwoLines ? ceil(2 * StarMapFont.lineHeight(font)) : lineHeight
            text = LabelText(
                size: CGSize(width: set.width, height: height), text: set.lines.joined(separator: "\n"),
                isTwoLines: isTwoLines, lineCount: set.lines.count
            )
        } else {
            text = nil
        }
        // Kept (nil too: a name too long for two lines isn't measured again).
        labelTexts[key] = .some(text)
        return text
    }

    /// A route word's size on screen (`routeWords`), in its own type: one line, as wide as it's drawn.
    func routeWordSize(_ word: String) -> CGSize {
        let font = StarMapFont.systemFont(ofSize: Self.routeWordPointSize, weight: .semibold)
        let width = NSAttributedString(string: word, attributes: [.font: font])
            .boundingRect(
                with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin], context: nil
            )
            .width
        return CGSize(width: ceil(width) + 1, height: ceil(StarMapFont.lineHeight(font)))
    }

    /// The "No key yet" caption's size on screen: a point over the labels' size, as caption is over caption2.
    var captionSize: CGSize {
        let fontSize = labelFontSize + 1
        if let cached = captionSizeCache, cached.fontSize == fontSize { return cached.size }
        let font = StarMapFont.systemFont(ofSize: fontSize, weight: .regular)
        let rect = NSAttributedString(string: String(localized: .starMapNoKeyYet), attributes: [.font: font])
            .boundingRect(with: CGSize(width: 1000, height: 100), options: [.usesLineFragmentOrigin], context: nil)
        let size = CGSize(width: ceil(rect.width) + 1, height: ceil(StarMapFont.lineHeight(font)))
        captionSizeCache = (fontSize, size)
        return size
    }

    @ObservationIgnored private var captionSizeCache: (fontSize: CGFloat, size: CGSize)?

    /// The caption's font size, for the canvas.
    var captionFontSize: CGFloat { labelFontSize + 1 }

    // MARK: - VoiceOver

    /// Each star's words for VoiceOver, made once per looks (`looksVersion`): a new key, title or link count
    /// makes the looks again.
    @ObservationIgnored private var accessibilityLabels: (version: Int, labels: [String: String]) = (-1, [:])

    /// "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. 2 transitions." for the star `id`.
    func accessibilityLabel(of id: String) -> String {
        if accessibilityLabels.version != looksVersion {
            var labels: [String: String] = [:]
            labels.reserveCapacity(looks.count)
            for look in looks {
                guard let song = songs[look.id] else { continue }
                labels[look.id] = NetworkText.starLabel(song, links: look.links)
            }
            accessibilityLabels = (looksVersion, labels)
        }
        return accessibilityLabels.labels[id] ?? ""
    }

    /// The stars for VoiceOver, where they sit on screen now, in reading order.
    private func refreshAccessibility() {
        guard !isStill else { return }
        guard isPlaced else {
            if !accessibleStars.isEmpty { accessibleStars = [] }
            return
        }
        // The order changes with the chart, its looks and the arrangement, not with the camera: worked out
        // again only then (up to 2,000 titles to sort).
        if readingOrderFor.map({ $0.0 != looksVersion || $0.1 != arrangement }) ?? true {
            let order: [String] = arrangement == .wheel
                ? WheelLayout.readingOrder(wheelEntries())
                : (layout.map { NetworkOrder.reading($0, graph: graph, titles: titles) } ?? [])
            readingRank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
            readingOrderFor = (looksVersion, arrangement)
        }
        let stars = looks.indices.map { i in
            let p = screen(positions[i])
            var frame = CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)
            if let spot = labelSpots[i], (labelTarget[i] ?? 0) > 0 {
                frame = frame.union(CGRect(x: p.x + spot.offset.x, y: p.y + spot.offset.y, width: spot.size.width, height: spot.size.height))
            }
            return AccessibleStar(id: looks[i].id, point: p, frame: frame, links: looks[i].links, rank: readingRank[looks[i].id] ?? i)
        }
        if stars != accessibleStars { accessibleStars = stars }
        // The Wheel's codes and hub, while the dial shows.
        var texts: [AccessibleText] = []
        if arrangement == .wheel, let wheel, morph == nil {
            let o = origin
            let r = wheel.radius * zoom
            for key in CamelotKey.all where key.letter == .b || showsInnerCodes {
                let d = key.letter == .b ? r * WheelLayout.rimRadius + codeOffset : r * Self.innerCodeRadius
                let p = WheelLayout.point(angle: WheelLayout.angle(of: key.number), radius: d)
                texts.append(AccessibleText(
                    id: "code-" + key.code, label: KeyName.accessibilityLabel(Camelot.fromCamelot(key)),
                    frame: CGRect(x: o.x + p.x - codeSize.width / 2, y: o.y + p.y - codeSize.height / 2, width: codeSize.width, height: codeSize.height)
                ))
            }
            if hubAlphaTarget > 0, let song = hubSong, song.key != nil {
                texts.append(AccessibleText(
                    id: "hub", label: KeyName.accessibilityLabel(song.key) + ". " + BPMText.accessibilityLabel(song.bpm),
                    frame: CGRect(x: o.x - 60, y: o.y - 32, width: 120, height: 76)
                ))
            }
            // "No key yet", over the cluster of songs with no key.
            if let caption = captionOnScreen {
                let size = captionSize
                texts.append(AccessibleText(
                    id: "noKeyYet", label: String(localized: .starMapNoKeyYet),
                    frame: CGRect(x: caption.x - size.width / 2, y: caption.y - size.height / 2, width: size.width, height: size.height)
                ))
            }
        }
        if texts != accessibleTexts { accessibleTexts = texts }
    }

    // MARK: - Hit testing

    /// The nearest star to a screen point within `radius` of its centre (or its core's rim plus `slack`,
    /// whichever reaches further).
    func hitStar(at point: CGPoint, radius: Double, slack: Double = 0) -> Int? {
        guard isPlaced else { return nil }
        let o = origin
        var best: (Int, Double)?
        for i in looks.indices {
            let x = o.x + positions[i].x * zoom - point.x
            let y = o.y + positions[i].y * zoom - point.y
            let d = (x * x + y * y).squareRoot()
            let reach = max(radius, coreRadius(i) + slack)
            guard d <= reach else { continue }
            if best == nil || d < best!.1 { best = (i, d) }
        }
        return best?.0
    }

    /// A tap picks the nearest star within 22pt on touch (44pt across), 12 with a pointer.
    var tapRadius: Double { isTouchDevice ? 22 : 12 }
    /// A drag that starts within the core's rim + 10 (at least 16pt) moves the star; anywhere else pans.
    var dragRadius: Double { isTouchDevice ? 16 : 10 }
    var dragSlack: Double { isTouchDevice ? 10 : 4 }

    // MARK: - Touch

    enum Touch {
        case idle
        /// Down, not moved yet: on a star (within drag reach) or the sky.
        case down(star: Int?, start: CGPoint)
        /// Dragging a star; `offset` keeps it where it was under the finger.
        case star(Int, offset: CGSize)
        case panning(last: CGPoint)
        case pinching
    }

    /// A finger or click went down or moved (a `DragGesture` with no minimum distance).
    func touchChanged(location: CGPoint, start: CGPoint) {
        lastTouchLocation = location
        let now = CACurrentMediaTime()
        if !touchIsDown {
            touchIsDown = true
            longPressed = false
            momentum = nil
            if cameraMove != nil {
                cameraMove = nil
                settleCamera()
            }
            if case .pinching = touch {} else {
                let star = morph == nil ? hitStar(at: start, radius: dragRadius, slack: dragSlack) : nil
                touch = .down(star: star, start: start)
                panSamples = [(now, location)]
                if let star {
                    pressed = looks[star].id
                    updateEmphasis()
                    scheduleLongPress(star)
                }
            }
        }
        switch touch {
        case .idle:
            break
        case let .down(star, start):
            let threshold = isTouchDevice ? 6.0 : 3.0
            guard hypot(location.x - start.x, location.y - start.y) > threshold else { return }
            longPressSerial += 1
            if let star, morph == nil {
                pickUp(star, grabbedAt: start, finger: location)
            } else {
                setPressed(nil)
                touch = .panning(last: start)
                touchChanged(location: location, start: start)
            }
        case let .star(i, offset):
            moveDragged(i, to: CGPoint(x: location.x + offset.width, y: location.y + offset.height))
        case let .panning(last):
            pan(by: CGSize(width: location.x - last.x, height: location.y - last.y))
            touch = .panning(last: location)
            panSamples.append((now, location))
            if panSamples.count > 6 { panSamples.removeFirst(panSamples.count - 6) }
            needsRest = true
        case .pinching:
            break
        }
    }

    /// The finger or click came up.
    func touchEnded(location: CGPoint) {
        touchIsDown = false
        longPressSerial += 1
        switch touch {
        case let .down(_, start):
            if !longPressed { tap(at: start) }
            setPressed(nil)
            touch = .idle
        case let .star(i, _):
            drop(i)
            touch = .idle
        case .panning:
            touch = .idle
            startMomentum()
        case .pinching:
            // The pinch ends on its own.
            break
        case .idle:
            break
        }
        longPressed = false
    }

    /// The gesture was cancelled (the system took it, a sheet came up): whatever it was doing ends where
    /// it is.
    func touchCancelled() {
        guard touchIsDown else { return }
        touchIsDown = false
        longPressSerial += 1
        if case let .star(i, _) = touch { drop(i) }
        setPressed(nil)
        touch = .idle
        relabel()
    }

    private func setPressed(_ id: String?) {
        guard pressed != id else { return }
        pressed = id
        updateEmphasis()
    }

    /// Touch: a long press selects the star (its nameplate holds the menu).
    private func scheduleLongPress(_ star: Int) {
        guard isTouchDevice else { return }
        longPressSerial += 1
        let serial = longPressSerial
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard let self, self.longPressSerial == serial, case let .down(down?, _) = self.touch, down == star,
                  star < self.looks.count else { return }
            self.longPressed = true
            let id = self.looks[star].id
            // With another star selected: a path from it to here.
            if let from = self.selection, from != id, let onPathTo = self.onPathTo {
                self.setPressed(nil)
                Haptics.mediumImpact()
                onPathTo(from, id)
                return
            }
            self.select(id)
            Haptics.mediumImpact()
        }
    }

    /// A tap or click: on a star, select it (a second tap on it goes to the tree); on the sky, clear the
    /// selection (a second tap fits).
    private func tap(at point: CGPoint) {
        pendingStar = nil
        let now = CACurrentMediaTime()
        let star = hitStar(at: point, radius: tapRadius)
        let isDouble = lastTap.map { last in
            now - last.time < 0.35 && last.star == star && hypot(point.x - last.point.x, point.y - last.point.y) < 40
        } ?? false
        lastTap = (star, now, point)
        if let star {
            let id = looks[star].id
            if isDouble {
                lastTap = nil
                onShowInTree?(id)
                return
            }
            if selection != id {
                select(id)
                Haptics.selection()
            }
        } else {
            if isDouble {
                lastTap = nil
                fit(animated: true)
                return
            }
            select(nil)
        }
    }

    // MARK: - Pinch and scroll

    /// A pinch, about the point between the fingers.
    func pinchChanged(magnification: CGFloat, anchor: CGPoint) {
        if case .star = touch { return }
        if pinchStart == nil {
            pinchStart = (StarMapCamera(zoom: zoom, center: center), anchor)
            touch = .pinching
            longPressSerial += 1
            setPressed(nil)
            momentum = nil
            cameraMove = nil
            isBusy = true
            needsRest = true
        }
        guard let start = pinchStart else { return }
        let z = clampedZoom(start.camera.zoom * Double(magnification))
        let c = viewport.safeCenter
        let p = MapPoint(
            x: start.camera.center.x + (start.anchor.x - c.x) / start.camera.zoom,
            y: start.camera.center.y + (start.anchor.y - c.y) / start.camera.zoom
        )
        zoom = z
        center = clamped(MapPoint(x: p.x - (start.anchor.x - c.x) / z, y: p.y - (start.anchor.y - c.y) / z))
        isFitted = false
    }

    func pinchEnded() {
        guard pinchStart != nil else { return }
        pinchStart = nil
        isBusy = false
        // A finger still down pans on from where it is.
        touch = touchIsDown ? .panning(last: lastTouchLocation) : .idle
        settleCamera()
    }

    /// The Mac's scroll wheel and trackpad, and an iPad trackpad's two-finger scroll: pans, or zooms about
    /// the pointer with ⌘ (or a pinch).
    func scrolled(by delta: CGSize, at point: CGPoint?, zooms: Bool) {
        guard isPlaced else { return }
        momentum = nil
        if cameraMove != nil { cameraMove = nil }
        if zooms {
            let anchor = point ?? viewport.safeCenter
            zoom(to: zoom * exp(Double(delta.height) * 0.01), anchor: anchor)
        } else {
            pan(by: delta)
        }
        // The stars moved under a pointer that stayed put: what it's over now is what a right click opens.
        rehover()
        scheduleRest()
    }

    /// The camera moved under the pointer (a trackpad pan, the scroll wheel, a spring that settled): the star
    /// under it is worked out again from where it is.
    private func rehover() {
        guard let pointer else { return }
        hover(at: pointer)
    }

    /// Settles the labels once the wheel has been still a moment.
    private func scheduleRest() {
        needsRest = true
        guard !restScheduled else { return }
        restScheduled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard let self else { return }
            self.restScheduled = false
            if !self.isMoving { self.rest() }
        }
    }

    // MARK: - Hover

    /// Where the pointer last was over the chart, while it's there.
    @ObservationIgnored private var pointer: CGPoint?

    /// The pointer moved over the chart, or left it.
    func hover(at point: CGPoint?) {
        pointer = point
        guard isPlaced else { return }
        if case .star = touch { return }
        let hit = point.flatMap { hitStar(at: $0, radius: tapRadius) }
        let id = hit.map { looks[$0].id }
        guard id != hovered else { return }
        hovered = id
        updateEmphasis()
        relabel()
    }

    // MARK: - Dragging

    private func pickUp(_ i: Int, grabbedAt start: CGPoint, finger: CGPoint) {
        cancelArrival()
        let p = screen(positions[i])
        let offset = CGSize(width: p.x - start.x, height: p.y - start.y)
        touch = .star(i, offset: offset)
        pressed = nil
        dragged = looks[i].id
        isBusy = true
        pluck = nil
        Haptics.softImpact()
        if arrangement == .constellations, morph == nil {
            var sim = self.sim ?? simulationNow()
            var free = reduceMotion ? Set<Int>() : sim.neighbourhood(of: i, hops: 2)
            free.remove(i)
            for (id, _) in pins {
                if let j = indexByID[id] { free.remove(j) }
            }
            if self.sim != nil {
                free.formUnion((0..<sim.count).filter { sim.free[$0] && sim.fixed[$0] == nil && $0 != i })
            }
            sim.setFree(free)
            simFreeCount = free.count
            sim.pin(i, at: layoutPoint(CGPoint(x: finger.x + offset.width, y: finger.y + offset.height)))
            sim.alphaTarget = NetworkSimulation.dragAlphaTarget
            sim.alphaDecay = NetworkSimulation.alphaDecay
            self.sim = sim
        }
        moveDragged(i, to: CGPoint(x: finger.x + offset.width, y: finger.y + offset.height))
        updateEmphasis()
        needsRest = true
    }

    /// A live simulation of Constellations where the stars stand, the hand-placed ones held.
    private func simulationNow() -> NetworkSimulation {
        guard let layout else { return NetworkSimulation(count: 0, links: [], radii: []) }
        var sim = layout.moving(to: positions).simulation()
        for (id, _) in pins {
            if let j = indexByID[id] { sim.pin(j, at: positions[j]) }
        }
        simTime = 0
        return sim
    }

    private func moveDragged(_ i: Int, to point: CGPoint) {
        let p = layoutPoint(point)
        if sim != nil, arrangement == .constellations {
            sim?.pin(i, at: p)
        }
        positions[i] = p
        kick()
        bump()
    }

    /// The drop (docs/design/star-map.md, Dragging): in Constellations the star stays and is pinned, and
    /// the forces cool; on the Wheel it springs home.
    private func drop(_ i: Int) {
        dragged = nil
        isBusy = false
        Haptics.lightImpact()
        if arrangement == .constellations, sim != nil, let layout {
            sim?.alphaTarget = 0
            sim?.alphaDecay = NetworkSimulation.dropAlphaDecay
            let p = positions[i]
            let pin = layout.isSwapped ? MapPoint(x: p.y, y: p.x) : p
            pins[looks[i].id] = pin
            hasPins = true
            if keepsPins { Self.savePin(looks[i].id, pin) }
            if reduceMotion { settleSimulationNow() }
        } else if i < wheelTargets.count {
            if reduceMotion {
                positions[i] = wheelTargets[i]
            } else {
                pluck = Pluck(index: i, from: positions[i], start: CACurrentMediaTime())
            }
        }
        updateEmphasis()
        kick()
    }

    /// A drag that's still going when the chart changes ends where it is.
    private func endDrag() {
        if case let .star(i, _) = touch, i < looks.count { drop(i) }
        if case .star = touch { touch = .idle }
        pluck = nil
    }

    /// Runs the forces to rest at once and keeps where the stars land.
    private func settleSimulationNow() {
        guard var sim else { return }
        sim.alphaTarget = 0
        sim.alphaDecay = NetworkSimulation.dropAlphaDecay
        var guardTicks = 0
        while !sim.isSettled, guardTicks < 400 {
            sim.tick()
            guardTicks += 1
        }
        if sim.count == positions.count { positions = sim.positions }
        self.sim = nil
        commitConstellation()
    }

    /// Keeps the chart as the drag left it, for this run and the cache (the pins are saved already).
    private func commitConstellation() {
        guard arrangement == .constellations, let layout, positions.count == layout.stars.count else { return }
        let moved = layout.moving(to: positions)
        self.layout = moved
        constellation = positions
        let plain = moved.isSwapped ? moved.swappingAxes() : moved
        computed = plain
        let key = key()
        computedKey = key
        wantedKey = key
        // His constellations alone go in the cache (the belt is laid round them each time); a chart holding a
        // route's visitors stays this window's.
        if key.visitors.isEmpty { Self.store(plain.removingBelt(), key: key.core) }
        // The Constellations' clouds re-form round where the stars came to rest.
        requestNebulae()
    }

    // MARK: - The morph

    /// Constellations to the Wheel or back (docs/design/star-map.md, Motion): each star travels on a smooth
    /// spring (0.8s), clockwise from 12 o'clock over 140ms, the camera fitting on the same spring; the dial
    /// draws on or fades. Reduce Motion crossfades.
    private func startMorph(to target: NetworkArrangement, animated: Bool) {
        cancelArrival()
        let to = targets(for: target)
        let camera = fitCamera(for: target)
        isFitted = true
        guard animated, isActive else {
            positions = to
            wheelness = Array(repeating: target == .wheel ? 1 : 0, count: looks.count)
            dialTrim = target == .wheel ? 1 : 0
            dialFade = dialTrim
            setFieldsAtRest()
            zoom = camera.zoom
            center = camera.center
            relabel(immediately: true)
            refreshAccessibility()
            bump()
            return
        }
        // The sweep: stars start in clockwise order of their place on the wheel.
        let angles = wheelTargets.map { WheelLayout.angle(of: $0) }
        let order = angles.indices.sorted { angles[$0] < angles[$1] }
        var delays = Array(repeating: 0.0, count: looks.count)
        let last = max(1, order.count - 1)
        for (rank, i) in order.enumerated() { delays[i] = 0.14 * Double(rank) / Double(last) }
        morph = Morph(
            start: CACurrentMediaTime(), from: positions, to: to, fromWheelness: wheelness,
            toWheel: target == .wheel, delays: delays, crossfade: reduceMotion,
            spring: Spring(duration: 0.8, bounce: 0), fromCamera: StarMapCamera(zoom: zoom, center: center), toCamera: camera,
            fit: true, dissolves: true
        )
        cameraMove = nil
        isBusy = true
        hideLabelsWhileMoving()
        kick()
    }

    /// A new chart (Show, the library, Tidy Up): the stars glide (0.5s), new ones fade in.
    private func startGlide(from: [MapPoint], to: [MapPoint], fit: Bool) {
        cancelArrival()
        let camera = fit ? fitCameraAfter(to) : StarMapCamera(zoom: zoom, center: center)
        morph = Morph(
            start: CACurrentMediaTime(), from: from, to: to, fromWheelness: wheelness,
            toWheel: arrangement == .wheel, delays: Array(repeating: 0, count: from.count), crossfade: reduceMotion,
            spring: Spring(duration: 0.5, bounce: 0), fromCamera: StarMapCamera(zoom: zoom, center: center), toCamera: camera,
            fit: fit, dissolves: false
        )
        if fit { isFitted = true }
        isBusy = true
        hideLabelsWhileMoving()
        kick()
    }

    /// Fit for the stars at `targets` (a glide's end).
    private func fitCameraAfter(_ targets: [MapPoint]) -> StarMapCamera {
        if arrangement == .wheel { return fitCamera(for: .wheel) }
        let saved = constellation
        constellation = targets
        defer { constellation = saved }
        return fitCamera(for: .constellations)
    }

    // MARK: - Stepping

    var isMoving: Bool {
        cameraMove != nil || momentum != nil || morph != nil || pluck != nil || sim != nil || routeStart != nil
            || leaving != nil || arrival != nil || intro != nil || isEasing
    }

    @ObservationIgnored private var isEasing = false

    /// Starts the display link if it isn't running.
    func kick() {
        guard isActive, !isStill else { return }
        if !clock.isRunning {
            lastStep = CACurrentMediaTime()
            isEasing = true
            clock.start()
        }
    }

    /// One frame: everything that moves steps on; at rest the link pauses and labels settle.
    private func step(_ now: CFTimeInterval) {
        let dt = min(max(now - lastStep, 0), 1.0 / 20)
        lastStep = now
        var moving = false
        if stepCamera(now) { moving = true }
        if stepMomentum(dt) { moving = true }
        if stepMorph(now) { moving = true }
        if stepSimulation(dt) { moving = true }
        if stepPluck(now) { moving = true }
        if stepRoute(now) { moving = true }
        if stepLeaving(now) { moving = true }
        if stepArrival(now) { moving = true }
        if stepIntro(now) { moving = true }
        let easing = stepEasing(dt)
        isEasing = easing
        if easing { moving = true }
        frame &+= 1
        if !moving {
            clock.stop()
            rest()
        }
    }

    /// Everything has stopped: labels go where they fit, VoiceOver's stars move, the nameplate returns.
    private func rest() {
        let busy = dragged != nil || pinchStart != nil
        if isBusy != busy { isBusy = busy }
        showPendingStar()
        guard needsRest else { return }
        needsRest = false
        // The camera or the stars came to rest under a pointer that may not have moved.
        if !busy { rehover() }
        // A key that arrived while the stars were busy (a morph, a drag) moves its star now.
        let targets = targets(for: arrangement)
        if isPlaced, !busy, targets.count == positions.count, positions != targets {
            startArrival(to: targets)
            if arrival != nil { return }
        }
        relabel(immediately: true)
        refreshAccessibility()
        refreshNebulaScale()
    }

    private func bump() {
        frame &+= 1
    }

    /// This frame, as plain values for the canvas. Reading it in a view's body subscribes the view to the
    /// frame count and the camera, so the canvas redraws once a frame while something moves.
    func scene(size: CGSize) -> StarMapScene {
        var s = StarMapScene()
        _ = frame
        s.size = size
        s.visible = CGRect(origin: .zero, size: size)
        s.origin = origin
        s.zoom = projectionZoom
        s.starScale = starScale
        s.chartAlpha = chartAlpha
        // Eased in and out, as the sky's own fade to 25% is.
        s.wordsAlpha = wordsAlpha * wordsAlpha * (3 - 2 * wordsAlpha)
        guard isPlaced, positions.count == looks.count, starAlpha.count == looks.count else { return s }
        s.positions = positions
        s.looks = looks
        s.lines = lines
        s.starAlpha = starAlpha
        s.glow = glow
        s.scale = scale
        s.spikes = spikes
        s.ringSelected = ringSelected
        s.ringHover = ringHover
        s.appear = appear
        s.wheelness = wheelness
        s.lineAlpha = lineAlpha
        s.lineDraw = lineDraw.count == lines.count ? lineDraw : []
        s.labels = labelSpots.compactMap { i, spot in
            i < looks.count ? StarMapScene.Label(index: i, spot: spot, alpha: labelAlpha[i] ?? 0) : nil
        }
        .sorted { $0.index < $1.index }
        if dialTrim > 0 || dialFade > 0 { s.wheelRadius = wheel?.radius }
        s.dialTrim = dialTrim
        s.dialFade = dialFade
        s.cellAlpha = cellAlpha
        s.hubAlpha = hubAlpha
        s.playing = playingIndex
        s.highContrast = highContrast
        s.route = highlight == nil && routeIndices.count > 1 ? routeIndices : []
        s.litHops = highlight?.hops.map { StarMapScene.Hop(from: $0.from, to: $0.to) } ?? []
        s.routeProgress = routeProgress
        s.wheelField = wheelField
        s.constellationField = constellationField
        s.wheelFieldAlpha = wheelFieldAlpha
        s.constellationFieldAlpha = constellationFieldAlpha
        s.litFields = litFields.map { StarMapScene.Lit(field: $0.field, alpha: $0.alpha) }
        s.laneFields = laneFields.map { lane in
            StarMapScene.Lit(
                field: lane.field,
                alpha: lane.alpha * (lane.arrangement == .wheel ? wheelFieldAlpha : constellationFieldAlpha)
            )
        }
        s.nebulaStrength = highContrast ? 0 : (reduceTransparency ? 0.5 : 1)
        s.showsInnerCodes = showsInnerCodes
        s.codeOffset = codeOffset
        s.hubTempoDrop = hubTempoDrop
        s.visitors = visitorIndices
        if s.wheelRadius != nil { s.noKeyCaption = captionOnScreen }
        return s
    }

    /// Where "No key yet" sits on screen: midway between the 6B code (a fixed distance outside the rim on
    /// screen) and the cluster's top row (in layout points, so nearer the rim as the dial zooms out). Nil with
    /// no cluster, or where they're too close for it (a huge dial at its smallest).
    var captionOnScreen: CGPoint? {
        guard let wheel, let cluster = wheel.cluster else { return nil }
        let o = origin
        let codeBottom = o.y + wheel.radius * WheelLayout.rimRadius * zoom + codeOffset + codeSize.height / 2
        let clusterTop = o.y + cluster.minY * zoom - StarMagnitude.first.coreDiameter / 2 * starScale
        guard clusterTop - codeBottom >= captionSize.height + 2 else { return nil }
        return CGPoint(x: o.x, y: (codeBottom + clusterTop) / 2)
    }

    /// The first charted song whose title holds `text` (any case), for the debug flags.
    func songID(matching text: String) -> String? {
        Self.songID(matching: text, sortedIDs: songIDs, titles: titles)
    }

    static func songID(matching text: String, sortedIDs: [String], titles: [String: String]) -> String? {
        let needle = text.lowercased()
        // Any song, charted or not: a route's stops may be unlinked visitors.
        return sortedIDs.first { (titles[$0] ?? "").lowercased().contains(needle) }
    }

    #if DEBUG
    /// `-StarhopNetworkDrag` (Debug): picks a star up, drags it 120pt right and 70 down over a second, holds
    /// it 2.5s (the "during" frame), then drops it (the "after" frame).
    func debugDrag(_ id: String) async {
        guard let i = indexByID[id], i < positions.count else { return }
        let start = screen(positions[i])
        touchChanged(location: start, start: start)
        for k in 1...30 {
            try? await Task.sleep(for: .milliseconds(33))
            let t = Double(k) / 30
            touchChanged(location: CGPoint(x: start.x + 120 * t, y: start.y + 70 * t), start: start)
        }
        try? await Task.sleep(for: .seconds(2.5))
        touchEnded(location: CGPoint(x: start.x + 120, y: start.y + 70))
    }
    #endif

    /// The key a song is played in on the hop the nameplate is about, when that differs from its own: only
    /// for a step on the route, from the saved transition out of the step before it (docs/design/desk, round
    /// 3: a star alone isn't a hop, so it shows no played key).
    func hopPlayedKey(into id: String) -> MusicalKey? {
        guard route.count > 1, let k = route.firstIndex(of: id), k > 0 else { return nil }
        let from = route[k - 1]
        let own = songs[id]?.key
        return transitions.values
            .filter { $0.from == from && $0.to == id && !$0.isDeleted && $0.toKey != nil && $0.toKey != own }
            .min { $0.id < $1.id }?
            .toKey
    }

    /// The rim's radius on screen, while the Wheel shows.
    var rimOnScreen: Double? {
        guard arrangement == .wheel, let wheel else { return nil }
        return wheel.radius * WheelLayout.rimRadius * zoom
    }

    /// How far the Wheel reaches from its centre on screen (the codes), while it shows.
    var dialExtentOnScreen: Double? {
        guard arrangement == .wheel, let wheel else { return nil }
        return wheel.extent * zoom
    }

    /// How far below its centre the Wheel reaches on screen: the codes, or the "No key yet" cluster under them.
    var dialBottomOnScreen: Double? {
        guard arrangement == .wheel, let wheel else { return nil }
        return wheel.bounds.maxY * zoom
    }

    /// The height of the line about keys (`KeyFindingLine`) at the bottom of the sky, while it shows (with its
    /// gap): over the iPhone's view control, on its own on iPad and the Mac.
    var statusLineHeight: CGFloat = 0

    /// The height of the line that says nothing is linked yet (`SkyNoLinksLine`) at the bottom of the sky, with
    /// Show All Songs under it under Linked Songs, while it shows (with its gap).
    var noLinksLineHeight: CGFloat = 0

    /// Where the selected star's nameplate sits while it's docked across the sky (iPhone at accessibility sizes;
    /// docs/design/map-larger-text.md, The nameplate), on screen: the names keep out from under it. Nil while it
    /// floats by its star, as at every other size.
    @ObservationIgnored private(set) var dockedNameplate: CGRect?

    /// The docked nameplate moved, came or went (`StarNameplateLayer`): the names are placed again round it.
    func setDockedNameplate(_ rect: CGRect?) {
        let changed: Bool = switch (rect, dockedNameplate) {
        case (nil, nil): false
        case let (new?, old?): abs(new.minX - old.minX) > 1 || abs(new.minY - old.minY) > 1
            || abs(new.width - old.width) > 1 || abs(new.height - old.height) > 1
        default: true
        }
        guard changed else { return }
        dockedNameplate = rect
        relabel()
    }

    /// The iPhone's view control at the bottom of the sky with the margin under it, as measured (MapScreen's
    /// `MapOverlays`); the estimate holds until the first layout. It grows with the text size.
    var viewControlHeight: CGFloat = 72

    /// Room a showcase sky (onboarding) keeps clear of the chart at its top and bottom, in a narrow sky, for the
    /// nameplates it shows (they'd cover labels over the chart). It's inside the viewport's insets, so the
    /// camera frames the chart in what's left; the nameplates are placed in the whole.
    var showcaseReserve = EdgeInsets()

    /// The visible area less the shell's floating chrome: the iPhone's view control at the bottom (iPad and
    /// the Mac have theirs in the toolbar), the line about keys and the line about links, and the route chip at
    /// the top while a route shows (MapScreen).
    var clearRect: CGRect {
        var r = visibleRect
        let bottom: CGFloat = (device == .phone ? viewControlHeight : 0) + statusLineHeight + noLinksLineHeight
        let top: CGFloat = route.count > 1 ? 56 : 0
        r.origin.y += top
        r.size.height = max(1, r.size.height - top - bottom)
        return r
    }

    /// The A codes sit inside the inner ring at 0.40R. On iPhone they show only from zoom 1.2, where there's
    /// room for them beside the chords and labels.
    var showsInnerCodes: Bool { device != .phone || zoom >= 1.2 }
    nonisolated static let innerCodeRadius = 0.40

    /// The hub's star: the selected one, kept while the hub fades.
    var hubSong: StarSong? {
        hubStar.flatMap { $0 < looks.count ? songs[looks[$0].id] : nil }
    }

    private func stepCamera(_ now: CFTimeInterval) -> Bool {
        guard let move = cameraMove else { return false }
        let t = now - move.start
        let p = move.spring.value(target: 1.0, time: t)
        let z0 = log(move.from.zoom), z1 = log(move.to.zoom)
        zoom = exp(z0 + (z1 - z0) * p)
        center = MapPoint(
            x: move.from.center.x + (move.to.center.x - move.from.center.x) * p,
            y: move.from.center.y + (move.to.center.y - move.from.center.y) * p
        )
        if t >= move.duration {
            zoom = move.to.zoom
            center = move.to.center
            cameraMove = nil
            needsRest = true
            return false
        }
        return true
    }

    /// The pan's momentum, slowing as a scroll view's does.
    private func startMomentum() {
        defer { settleCamera() }
        guard isTouchDevice, panSamples.count >= 2, let first = panSamples.first, let last = panSamples.last else { return }
        let dt = last.time - first.time
        guard dt > 0.005, CACurrentMediaTime() - last.time < 0.08 else { return }
        let v = CGVector(dx: (last.point.x - first.point.x) / dt, dy: (last.point.y - first.point.y) / dt)
        guard hypot(v.dx, v.dy) > 80 else { return }
        momentum = v
        kick()
    }

    private func stepMomentum(_ dt: Double) -> Bool {
        guard var v = momentum else { return false }
        let before = center
        pan(by: CGSize(width: v.dx * dt, height: v.dy * dt))
        let decay = exp(-2.2 * dt)
        v.dx *= decay
        v.dy *= decay
        // Stopped at an edge, or slow enough.
        if center == before || hypot(v.dx, v.dy) < 12 {
            momentum = nil
            needsRest = true
            return false
        }
        momentum = v
        return true
    }

    /// `-StarhopNetworkMorphAt <seconds>` (Debug): the arrangement morph holds at that moment, for its frames.
    private static func morphHold(after t: Double, _ morph: Morph) -> Double? {
        #if DEBUG
        guard morph.dissolves, let hold = DebugFlags.double("StarhopNetworkMorphAt"), t >= hold, hold < morph.duration else { return nil }
        return hold
        #else
        return nil
        #endif
    }

    private func stepMorph(_ now: CFTimeInterval) -> Bool {
        guard let morph else { return false }
        let hold = Self.morphHold(after: now - morph.start, morph)
        let t = hold ?? (now - morph.start)
        let holding = hold != nil
        let n = min(morph.from.count, positions.count)
        if morph.crossfade {
            // Reduce Motion: out over 0.1s, swap, in over 0.1s.
            if t < 0.1 {
                chartAlpha = 1 - t / 0.1
            } else {
                for i in 0..<n { positions[i] = morph.to[i] }
                wheelness = Array(repeating: morph.toWheel ? 1 : 0, count: wheelness.count)
                dialTrim = morph.toWheel ? 1 : 0
                dialFade = dialTrim
                if morph.dissolves { setFieldsAtRest() }
                if morph.fit {
                    zoom = morph.toCamera.zoom
                    center = morph.toCamera.center
                }
                chartAlpha = min(1, (t - 0.1) / 0.1)
            }
        } else {
            if morph.dissolves { stepFields(t, toWheel: morph.toWheel) }
            let target = morph.toWheel ? 1.0 : 0.0
            for i in 0..<n {
                let p = morph.spring.value(target: 1.0, time: max(0, t - morph.delays[i]))
                let a = morph.from[i], b = morph.to[i]
                positions[i] = MapPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p)
                if i < wheelness.count, i < morph.fromWheelness.count {
                    wheelness[i] = morph.fromWheelness[i] + (target - morph.fromWheelness[i]) * p
                }
            }
            if morph.fit {
                let p = morph.spring.value(target: 1.0, time: t)
                let z0 = log(morph.fromCamera.zoom), z1 = log(morph.toCamera.zoom)
                zoom = exp(z0 + (z1 - z0) * p)
                center = MapPoint(
                    x: morph.fromCamera.center.x + (morph.toCamera.center.x - morph.fromCamera.center.x) * p,
                    y: morph.fromCamera.center.y + (morph.toCamera.center.y - morph.fromCamera.center.y) * p
                )
            }
            // The dial: drawn on from 12 o'clock (0.6s), cells and codes from 0.25s (0.35s); or faded (0.2s).
            if morph.toWheel {
                if dialTrim < 1 || dialFade < 1 {
                    let u = min(1, t / 0.6)
                    dialTrim = max(dialTrim, u < 0.5 ? 2 * u * u : 1 - pow(-2 * u + 2, 2) / 2)
                    dialFade = max(dialFade, min(1, max(0, (t - 0.25) / 0.35)))
                }
            } else if dialFade > 0 {
                dialFade = max(0, min(dialFade, 1 - t / 0.2))
                if dialFade == 0 { dialTrim = 0 }
            }
        }
        // Fresh stars fade in.
        for i in appear.indices where appear[i] < 1 {
            appear[i] = min(1, t / 0.35)
        }
        guard t >= morph.duration, !holding else { return true }
        for i in 0..<n { positions[i] = morph.to[i] }
        wheelness = Array(repeating: morph.toWheel ? 1 : 0, count: wheelness.count)
        appear = Array(repeating: 1, count: appear.count)
        dialTrim = morph.toWheel ? 1 : 0
        dialFade = dialTrim
        chartAlpha = 1
        if morph.dissolves { setFieldsAtRest() }
        if morph.fit {
            zoom = morph.toCamera.zoom
            center = morph.toCamera.center
        }
        self.morph = nil
        if arrangement == .constellations { constellation = positions }
        needsRest = true
        return false
    }

    private func stepSimulation(_ dt: Double) -> Bool {
        guard var sim, sim.count == positions.count else {
            if sim != nil { sim = nil }
            return false
        }
        simTime += dt
        var ticks = Int(simTime * 60)
        simTime -= Double(ticks) / 60
        ticks = min(ticks, 3)
        // Over 120 free stars, a tick every other frame.
        simFrame &+= 1
        if simFreeCount > 120 { ticks = simFrame % 2 == 0 ? min(ticks, 1) : 0 }
        for _ in 0..<ticks { sim.tick() }
        positions = sim.positions
        if sim.isSettled, dragged == nil {
            self.sim = nil
            commitConstellation()
            needsRest = true
            return false
        }
        self.sim = sim
        return true
    }

    private func stepPluck(_ now: CFTimeInterval) -> Bool {
        guard let pluck, pluck.index < positions.count, pluck.index < wheelTargets.count else {
            pluck = nil
            return false
        }
        let t = now - pluck.start
        let spring = Spring(duration: 0.45, bounce: 0.35)
        let p = spring.value(target: 1.0, time: t)
        let home = wheelTargets[pluck.index]
        positions[pluck.index] = MapPoint(x: pluck.from.x + (home.x - pluck.from.x) * p, y: pluck.from.y + (home.y - pluck.from.y) * p)
        guard t >= 0.9 else { return true }
        positions[pluck.index] = home
        self.pluck = nil
        needsRest = true
        return false
    }

    /// Selection, hover and press values ease to their targets in about 0.25s; the scale springs.
    private func stepEasing(_ dt: Double) -> Bool {
        let k = 1 - exp(-dt / 0.06)
        var moving = false
        func ease(_ values: inout [Double], _ targets: [Double]) {
            for i in values.indices where i < targets.count {
                let d = targets[i] - values[i]
                if abs(d) < 0.002 {
                    values[i] = targets[i]
                } else {
                    values[i] += d * k
                    moving = true
                }
            }
        }
        ease(&starAlpha, starAlphaTarget)
        ease(&glow, glowTarget)
        ease(&spikes, spikesTarget)
        ease(&ringSelected, ringSelectedTarget)
        ease(&ringHover, ringHoverTarget)
        ease(&lineAlpha, lineAlphaTarget)
        ease(&cellAlpha, cellAlphaTarget)
        let hd = hubAlphaTarget - hubAlpha
        if abs(hd) < 0.002 { hubAlpha = hubAlphaTarget } else { hubAlpha += hd * k; moving = true }
        // A showcase sky's words step evenly; the scene eases them (`setWordsShown`).
        let wordsTarget = wordsShown ? 1.0 : 0.0
        if wordsAlpha != wordsTarget {
            let wordsStep = dt / (reduceMotion ? 0.2 : 0.6)
            wordsAlpha = wordsTarget > wordsAlpha ? min(wordsTarget, wordsAlpha + wordsStep) : max(wordsTarget, wordsAlpha - wordsStep)
            moving = true
        }
        if hubAlpha == 0, hubAlphaTarget == 0 { hubStar = selection.flatMap { indexByID[$0] } }
        for (i, target) in labelTarget {
            let value = labelAlpha[i] ?? 0
            let d = target - value
            if abs(d) < 0.01 {
                labelAlpha[i] = target
                if target == 0 {
                    labelSpots[i] = nil
                    labelAlpha[i] = nil
                    labelTarget[i] = nil
                }
            } else {
                labelAlpha[i] = value + d * k
                moving = true
            }
        }
        for (id, target) in plateTarget {
            let value = plateAlpha[id] ?? 0
            let d = target - value
            if abs(d) < 0.01 {
                plateAlpha[id] = target
            } else {
                plateAlpha[id] = value + d * k
                moving = true
            }
        }
        // Find a Path's lane fades in over 0.6s with the route's draw, and out as it clears.
        let laneStep = dt / 0.6
        for index in laneFields.indices.reversed() {
            let d = laneFields[index].target - laneFields[index].alpha
            if abs(d) <= laneStep || reduceMotion {
                laneFields[index].alpha = laneFields[index].target
                if laneFields[index].target == 0 { laneFields.remove(at: index) }
            } else {
                laneFields[index].alpha += d > 0 ? laneStep : -laneStep
                moving = true
            }
        }
        // The selection's nebula overlays crossfade.
        for index in litFields.indices.reversed() {
            let d = litFields[index].target - litFields[index].alpha
            if abs(d) < 0.01 {
                litFields[index].alpha = litFields[index].target
                if litFields[index].target == 0 { litFields.remove(at: index) }
            } else {
                litFields[index].alpha += d * k
                moving = true
            }
        }
        // The pick-up's spring (0.3s, a little bounce), in small steps so it stays stable.
        let spring = Spring(duration: 0.3, bounce: 0.3)
        let stiffness = spring.stiffness, damping = spring.damping
        var remaining = dt
        while remaining > 0 {
            let h = min(remaining, 1.0 / 240)
            remaining -= h
            for i in scale.indices where i < scaleTarget.count {
                let x = scale[i] - scaleTarget[i]
                if abs(x) < 0.0005, abs(scaleVelocity[i]) < 0.005 {
                    scale[i] = scaleTarget[i]
                    scaleVelocity[i] = 0
                    continue
                }
                scaleVelocity[i] += (-stiffness * x - damping * scaleVelocity[i]) * h
                scale[i] += scaleVelocity[i] * h
                moving = true
            }
        }
        return moving
    }

    struct CameraMove {
        let start: CFTimeInterval
        let from: StarMapCamera
        let to: StarMapCamera
        let spring: Spring
        var duration: Double { min(spring.settlingDuration, 1.2) }
    }

    struct Morph {
        let start: CFTimeInterval
        let from: [MapPoint]
        let to: [MapPoint]
        let fromWheelness: [Double]
        let toWheel: Bool
        let delays: [Double]
        let crossfade: Bool
        let spring: Spring
        let fromCamera: StarMapCamera
        let toCamera: StarMapCamera
        let fit: Bool
        /// Switching arrangement: the clouds dissolve and re-form (a glide keeps them).
        let dissolves: Bool
        var duration: Double {
            crossfade ? 0.2 : max(min(spring.settlingDuration, 1.1) + (delays.max() ?? 0), dissolves ? 0.8 : 0)
        }
    }

    struct Pluck {
        let index: Int
        let from: MapPoint
        let start: CFTimeInterval
    }
}

// MARK: - The intro (onboarding's first page)

extension NetworkModel {
    /// The first look's arrival: when each star starts to fade in and each line to draw on, after `start`.
    struct Intro {
        let start: CFTimeInterval
        let starDelays: [Double]
        let lineDelays: [Double]

        /// How long one star takes to fade in, and one line to draw on (`Motion.drawOn`'s 0.35s).
        static let starFade = 0.25
        static let lineDraw = 0.35
        /// The gap between one star and the next, and one line and the next.
        static let starStagger = 0.03
        static let lineStagger = 0.04

        var duration: Double {
            max((starDelays.max() ?? 0) + Self.starFade, (lineDelays.max() ?? 0) + Self.lineDraw)
        }
    }

    /// Onboarding's first page (docs/design/onboarding.md, The sky): the stars come in most-linked first, 30ms
    /// apart, then the lines draw on one after another, as after a hop. A placed sky only; under Reduce Motion
    /// there's nothing to play and the sky shows whole.
    func playIntro() {
        guard isPlaced, !looks.isEmpty, !reduceMotion, !Motion.systemReduceMotion else { return }
        let order = looks.indices.sorted { (looks[$0].links, -$0) > (looks[$1].links, -$1) }
        var rank = Array(repeating: 0, count: looks.count)
        for (r, i) in order.enumerated() { rank[i] = r }
        let starDelays = rank.map { Double($0) * Intro.starStagger }
        let starsIn = (starDelays.max() ?? 0) + Intro.starFade
        // A line draws once both its stars are in, in the order its stars came.
        let lineOrder = lines.indices.sorted { a, b in
            let ka = (max(rank[lines[a].from], rank[lines[a].to]), min(rank[lines[a].from], rank[lines[a].to]))
            let kb = (max(rank[lines[b].from], rank[lines[b].to]), min(rank[lines[b].from], rank[lines[b].to]))
            return ka == kb ? a < b : ka < kb
        }
        var lineDelays = Array(repeating: 0.0, count: lines.count)
        for (step, l) in lineOrder.enumerated() { lineDelays[l] = starsIn + Double(step) * Intro.lineStagger }
        appear = Array(repeating: 0, count: looks.count)
        lineDraw = Array(repeating: 0, count: lines.count)
        #if DEBUG
        if TakeDirector.selected?.name == .skyArrive {
            intro = Intro(start: CACurrentMediaTime(), starDelays: starDelays, lineDelays: lineDelays)
            kick()
            return
        }
        #endif
        intro = Intro(start: CACurrentMediaTime() + 0.1, starDelays: starDelays, lineDelays: lineDelays)
        kick()
    }

    /// Stops the intro where it is and shows the sky whole (a page turned before it finished).
    func finishIntro() {
        guard intro != nil else { return }
        intro = nil
        appear = Array(repeating: 1, count: appear.count)
        lineDraw = []
        bump()
    }

    fileprivate func stepIntro(_ now: CFTimeInterval) -> Bool {
        guard let intro else { return false }
        #if DEBUG
        // Keep the first look's ordering and ease when the larger demo sky has to fit eight beats (video.md).
        let speed = if let take = TakeDirector.selected, take.name == .skyArrive {
            max(1, intro.duration / (8 * take.timing.secondsPerBeat))
        } else { 1.0 }
        let t = (now - intro.start) * speed
        #else
        let t = now - intro.start
        #endif
        for i in 0..<min(appear.count, intro.starDelays.count) {
            let u = min(1, max(0, (t - intro.starDelays[i]) / Intro.starFade))
            appear[i] = u * u * (3 - 2 * u)
        }
        if lineDraw.count == intro.lineDelays.count {
            for l in lineDraw.indices {
                let u = min(1, max(0, (t - intro.lineDelays[l]) / Intro.lineDraw))
                lineDraw[l] = 1 - pow(1 - u, 3)
            }
        }
        guard t >= intro.duration else { return true }
        self.intro = nil
        appear = Array(repeating: 1, count: appear.count)
        lineDraw = []
        needsRest = true
        return false
    }
}

#if canImport(UIKit)
enum StarMapFont {
    static func systemFont(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont {
        UIFont.systemFont(ofSize: size, weight: weight)
    }

    static func lineHeight(_ font: UIFont) -> CGFloat { font.lineHeight }
}
#else
enum StarMapFont {
    static func systemFont(ofSize size: CGFloat, weight: NSFont.Weight) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight)
    }

    static func lineHeight(_ font: NSFont) -> CGFloat { font.ascender - font.descender + font.leading }
}
#endif
