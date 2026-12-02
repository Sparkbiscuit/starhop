import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Booth (docs/design/booth.md) is the cue sheet beside the controller. The Star Map frames Now and
/// Up Next above the songs and their clocks. Mixed In logs the hop while Back and Request stay within reach.
/// On a Duo half open, the standing half keeps the night's constellation and the hands use the flat half.
struct BoothScreen: View {
    /// Closes Booth: the cover on iOS, the window on the Mac.
    let onClose: () -> Void

    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.self) private var environment
    @ScaledMetric(relativeTo: .title) private var typeScale: CGFloat = 100
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    @State private var isRequesting = false
    @State private var isEnding = false
    @State private var isNightListShown = false
    @State private var isNoteExpanded = false
    /// On a phone at accessibility sizes, where the whole sheet scrolls: the scroll view's height, and Now and Up
    /// Next's height leaving off nothing, the note, and the note and the technique (`narrowDropping`).
    @State private var narrowScrollHeight: CGFloat = 0
    @State private var narrowPlayingHeights: [CGFloat] = [0, 0, 0]
    /// The tabletop strip's newest line, drawing in after Mixed In.
    @State private var reveal = 1.0
    @State private var faderMotion = BoothFaderMotion()
    /// The option the Mac's arrow keys are on.
    @State private var keyedOption: String?
    @FocusState private var isFocused: Bool
    /// VoiceOver on Up Next after a pick (`choose`).
    @AccessibilityFocusState private var isUpNextFocused: Bool
    #if os(iOS)
    /// The window's model: Jot (an Action button press, Control Center, a quick action, ⌘N) comes up inside
    /// the cover, which a sheet from the window's root can't (`JotHost`). The Mac's Booth window is its own
    /// window, where Jot opens in the main one.
    @Environment(AppModel.self) private var app: AppModel?
    /// Held for a moment while Booth's own sheets close to make room for Jot.
    @State private var jotHold = false
    #endif
    /// The hinge and the fold as `BoothHingeReader` last read them (an iPhone Duo on iOS 27.1).
    @State private var hinge: BoothFold.Hinge?
    @State private var foldLine: BoothFold.Line?
    /// The hinge has been read at least once, so a change from here on is the Duo moving.
    @State private var hasReadHinge = false
    /// The posture Booth is laid out for: the hinge's once it has held for `BoothFold.settle`.
    @State private var posture: BoothFold.Posture = .flat
    @State private var hasSettledPosture = false
    #if DEBUG
    /// `-StarhopBoothTabletop tabletop,<seconds>`: the stand-in hinge has half opened.
    @State private var isForcedHingeOpen = BoothTabletop.forcedDelay == nil
    #endif

    var body: some View {
        GeometryReader { proxy in
            let layout = Layout(size: proxy.size, regularWidth: isRegularWidth)
            let metrics = BoothMetrics(size: layout.metricsSize, scale: typeScale / 100, increasedContrast: contrast == .increased)
            let plan = booth.plan
            let read = readPosture(size: proxy.size)
            let edges = Edges(safeArea: proxy.safeAreaInsets, metrics: metrics)
            ZStack {
                Color.boothBlack.ignoresSafeArea()
                if booth.night?.played.isEmpty != false {
                    empty(metrics)
                        .padding(.top, edges.top)
                } else if case .tabletop(let fold) = posture {
                    tabletop(
                        plan: plan,
                        metrics: BoothMetrics(size: .tabletop, scale: typeScale / 100, increasedContrast: contrast == .increased),
                        fold: fold, size: proxy.size
                    )
                    .transition(.opacity)
                } else if case .book(let fold) = posture {
                    wide(plan: plan, metrics: metrics, width: proxy.size.width, edges: edges, fold: fold)
                        .transition(.opacity)
                } else if layout.isWide {
                    wide(plan: plan, metrics: metrics, width: proxy.size.width, edges: edges)
                        .transition(.opacity)
                } else {
                    narrow(plan: plan, metrics: metrics, width: proxy.size.width, edges: edges)
                        .transition(.opacity)
                }
            }
            #if os(iOS)
            .background {
                if BoothTabletop.isEnabled {
                    BoothHingeReader { hinge, line in
                        self.hinge = hinge
                        foldLine = line
                        hasReadHinge = true
                    }
                    .accessibilityHidden(true)
                }
            }
            #endif
            .task(id: read) { await settle(read) }
            #if DEBUG
            .task {
                guard TakeDirector.selected?.name != .duoFold else { return }
                guard let delay = BoothTabletop.forcedDelay, !isForcedHingeOpen else { return }
                try? await Task.sleep(for: .seconds(delay))
                isForcedHingeOpen = true
            }
            #endif
            .sheet(isPresented: $isRequesting) {
                BoothRequestSheet(metrics: metrics, context: nowContext(plan)) { booth.request($0) }
                    #if os(iOS)
                    .presentationDetents([.large])
                    #endif
                    .presentsPlans()
            }
            .sheet(isPresented: $isEnding) {
                BoothEndSheet(metrics: metrics, onEnd: endNight)
                    .presentsPlans()
            }
            .sheet(isPresented: $isNightListShown) {
                BoothNightList(metrics: metrics)
                    .presentsPlans()
            }
        }
        #if os(iOS)
        .sheet(item: jotRequest) { request in
            JotSheet(request: request)
                .preferredColorScheme(.dark)
                .presentsPlans()
                .presentationDetents([.large])
                .presentationSizing(.form)
                // On the sample sky, a Jot is their own: Apple Music's songs, into their library.
                .sampleSkyHome()
        }
        .onChange(of: app?.jotRequest) { _, request in
            guard request != nil, hasBoothSheet else { return }
            // Request, End or the night's list is up and Jot can't open over it: they close, and Jot follows.
            isRequesting = false
            isEnding = false
            isNightListShown = false
            jotHold = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                jotHold = false
            }
        }
        #endif
        .preferredColorScheme(.dark)
        .foregroundStyle(Color.boothInk)
        // Gold is Mixed In's alone here: the text cursor and system controls take Booth's white.
        .tint(Color.boothInk)
        .modifier(KeepsScreenAwake())
        .focusedSceneValue(\.boothBack, BoothBackAction(canGoBack: (booth.night?.played.count ?? 0) > 1) { booth.back() })
        #if os(iOS)
        .statusBarHidden()
        #endif
        #if os(macOS)
        // The Mac's keys (docs/design/booth.md): ↑ ↓ through the options, Return makes one Up Next, R asks
        // for a request. ⌘Return, ⌘F, ⌘Z and ⌘. are the buttons' own shortcuts.
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(.upArrow) { moveKey(-1, plan: booth.plan) }
        .onKeyPress(.downArrow) { moveKey(1, plan: booth.plan) }
        .onKeyPress(.return) { chooseKeyed(plan: booth.plan) }
        .onKeyPress("r") {
            guard booth.night?.played.isEmpty == false else { return .ignored }
            isRequesting = true
            return .handled
        }
        #endif
        .onAppear {
            booth.isShowing = true
            // The sound is the controller's: a preview leaking into the booth monitors would be a disaster.
            player.stop()
            isFocused = true
            #if DEBUG
            if let sheet = BoothDebugLaunch.sheet {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(800))
                    switch sheet {
                    case "end": isEnding = true
                    case "night": isNightListShown = true
                    case "request": isRequesting = true
                    default: break
                    }
                }
            }
            #endif
        }
        #if DEBUG
        .takeDirector(.booth, ready: booth.night?.upNext != nil) { action, _ in
            if case .command(.fold) = action { isForcedHingeOpen = true }
        }
        #endif
        .onDisappear { booth.isShowing = false }
        .onChange(of: booth.night?.upNext) { isNoteExpanded = false }
        // A song deleted on another device leaves the night; the songs showing are always ones the library has.
        .onChange(of: library.revision, initial: true) { booth.reconcile() }
        .onChange(of: booth.night?.played.count ?? 0) { old, new in
            guard new > old, !reduceMotion else { return }
            reveal = 0
            withAnimation(.easeOut(duration: 0.3)) { reveal = 1 }
        }
    }

    #if os(iOS)
    private var hasBoothSheet: Bool { isRequesting || isEnding || isNightListShown }

    /// The jot to show: not while one of Booth's sheets is up or just closing.
    private var jotRequest: Binding<AppModel.JotRequest?> {
        Binding(
            get: { jotHold || hasBoothSheet ? nil : app?.jotRequest },
            set: { app?.jotRequest = $0 }
        )
    }
    #endif

    /// The room Booth has across: regular on iPad, an iPhone Duo opened out and the Mac.
    private var isRegularWidth: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }

    // MARK: - Layout

    @MainActor
    private struct Layout {
        let size: CGSize
        /// The window is regular across (an iPad, an iPhone Duo opened out, the Mac), so Booth's type grows.
        let regularWidth: Bool

        /// Two columns: landscape on iPhone and iPad, and a Mac window wider than 900pt.
        var isWide: Bool {
            #if os(macOS)
            size.width > 900
            #else
            size.width > size.height
            #endif
        }

        var metricsSize: BoothMetrics.Size {
            #if os(macOS)
            return isWide ? .large : .padPortrait
            #else
            // An iPhone on its side, the Max's regular width included: the iPhone's type at 0.82.
            if isWide, size.height < 500 { return .phoneLandscape }
            guard regularWidth else { return .phone }
            return isWide ? .large : .padPortrait
            #endif
        }
    }

    /// Where Booth's content starts and ends inside the window. The bottom row sits lower than the safe area
    /// on a phone (the home indicator's strip is touchable), so Up Next and the options keep their room; the
    /// Mac's window buttons get 40pt over End.
    private struct Edges {
        let top: CGFloat
        let bottom: CGFloat
        let safeTop: CGFloat

        init(safeArea: EdgeInsets, metrics: BoothMetrics) {
            safeTop = safeArea.top
            #if os(macOS)
            top = max(0, 40 - safeArea.top)
            #else
            top = metrics.size == .large || metrics.size == .padPortrait ? 12 : 0
            #endif
            let roomy = metrics.size == .large || metrics.size == .padPortrait
            if metrics.size == .phoneLandscape {
                // On its side the home indicator's strip is a gesture: Back, Mixed In and Request sit above
                // the whole bottom safe area, so Mixed In's target never meets it.
                bottom = safeArea.bottom + 2
            } else {
                bottom = max(safeArea.bottom - 20, 0) + (roomy ? 12 : 2)
            }
        }
    }

    /// At accessibility sizes Now and Up Next can't stay pinned: everything scrolls together.
    private var scrollsTogether: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    /// At accessibility sizes Back and Request are their glyphs, named for VoiceOver.
    private var barGlyphsOnly: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    /// On a phone the map ends behind the start of the cue sheet. The options scroll under the clocks,
    /// or the whole sheet scrolls at accessibility sizes.
    private func narrow(plan: BoothPlan, metrics: BoothMetrics, width: CGFloat, edges: Edges) -> some View {
        let height: CGFloat = metrics.size == .phone ? 270 : 220
        let gap = metrics.space(26)
        // The band's foot runs under the cue sheet; its sky has faded out above it.
        let underlap: CGFloat = 30
        return VStack(spacing: 0) {
            mapHeader(plan: plan, metrics: metrics, edges: edges, width: width, height: height, underlap: underlap)
                .padding(.bottom, -underlap)
            routeLine(metrics)
                .padding(.horizontal, metrics.margin)
            ViewThatFits(in: .vertical) {
                if !scrollsTogether {
                    VStack(spacing: 0) {
                        playing(plan: plan, metrics: metrics, gap: gap)
                            .fixedSize(horizontal: false, vertical: true)
                        ScrollView {
                            options(plan: plan, metrics: metrics, firstTop: gap)
                                .padding(.bottom, 36)
                        }
                        .frame(minHeight: 44)
                        .scrollIndicators(.hidden)
                        .overlay(alignment: .bottom) { fade(36) }
                        // Under Up Next: it waits for the old Up Next to fade out before it moves into its room, and
                        // on a pick for the old list to fade out before it makes room for Up Next.
                        .animation(listMove, value: booth.night?.nowID)
                        .animation(pickListMove, value: booth.night?.upNext)
                    }
                }
                ScrollView {
                    VStack(spacing: 0) {
                        playing(plan: plan, metrics: metrics, gap: gap, dropping: narrowDropping)
                            .background(alignment: .top) {
                                if scrollsTogether { narrowPlayingProbe(plan: plan, metrics: metrics, gap: gap) }
                            }
                        options(plan: plan, metrics: metrics, firstTop: gap)
                    }
                    .padding(.bottom, 36)
                }
                .scrollIndicators(.hidden)
                .overlay(alignment: .bottom) { fade(36) }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { narrowScrollHeight = $0 }
            }
            .padding(.horizontal, metrics.margin)
            VStack(spacing: 0) {
                crossfader(plan: plan, metrics: metrics)
                    .padding(.horizontal, 8)
                HStack(spacing: 16) {
                    backButton(metrics)
                    Spacer(minLength: 0)
                    requestButton(metrics)
                }
                .padding(.horizontal, metrics.margin)
            }
            .modifier(BoothFoot())
            .padding(.bottom, edges.bottom)
        }
        .ignoresSafeArea(.container, edges: .bottom)
    }

    /// Whole lines Up Next leaves off on a phone at accessibility sizes, where the whole sheet scrolls: the fade over
    /// the scroll view's foot is for the options passing under it, never for Up Next's own words, so where its
    /// block would end inside the fade it gives up its note, then its technique and rating, a line at a time and
    /// whole (the art director's gate, 2026-12-02: "bars ★" was cut at mid-height). A tap on the block brings
    /// them back (`isNoteExpanded`). Nothing is left off at other sizes.
    private var narrowDropping: Int {
        guard scrollsTogether, !isNoteExpanded, narrowScrollHeight > 0 else { return 0 }
        let room = narrowScrollHeight - 36
        return (0...2).first { narrowPlayingHeights[$0] <= room } ?? 2
    }

    /// Now and Up Next as they'd stand leaving off nothing, the note, and the note and the technique, drawn
    /// nowhere: their heights choose `narrowDropping` without the block it chooses for measuring itself.
    /// The three spelled out, not a `ForEach`: this sits inside the narrow layout's `ViewThatFits`, whose children SwiftUI's
    /// async renderer resolves off the main thread, and a `ForEach` there runs its main-actor closure from that thread
    /// (it stopped Jot, 2026-12-02; WholeCredit has the story).
    private func narrowPlayingProbe(plan: BoothPlan, metrics: BoothMetrics, gap: CGFloat) -> some View {
        ZStack(alignment: .top) {
            narrowPlayingProbe(plan: plan, metrics: metrics, gap: gap, dropping: 0)
            narrowPlayingProbe(plan: plan, metrics: metrics, gap: gap, dropping: 1)
            narrowPlayingProbe(plan: plan, metrics: metrics, gap: gap, dropping: 2)
        }
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One of the probe's three: Now and Up Next leaving off `dropping` blocks, reporting its height.
    private func narrowPlayingProbe(plan: BoothPlan, metrics: BoothMetrics, gap: CGFloat, dropping: Int) -> some View {
        playing(plan: plan, metrics: metrics, gap: gap, dropping: dropping, isProbe: true)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                if narrowPlayingHeights[dropping] != height { narrowPlayingHeights[dropping] = height }
            }
    }

    /// Two columns with one chart across the top. In short landscape the chart gives up its height
    /// first so the cue sheet and controls stay within reach (docs/design/booth.md, v3.1 gate).
    private func wide(plan: BoothPlan, metrics: BoothMetrics, width: CGFloat, edges: Edges, fold: MapRect? = nil) -> some View {
        let inner = width - 2 * metrics.margin
        let gap = max(metrics.space(40), fold.map { CGFloat($0.width) + 24 } ?? 0)
        let split: CGFloat = metrics.size == .phoneLandscape ? 0.5 : 0.55
        let leading = max(0, fold.map {
            CGFloat(BoothFold.bookColumns(window: MapSize(width: Double(width), height: 0), fold: $0).leading)
                - metrics.margin - gap / 2
        } ?? (inner * split - gap / 2))
        let trailing = max(0, inner - leading - gap)
        return VStack(alignment: .leading, spacing: 0) {
            if metrics.size == .phoneLandscape {
                shortWide(plan: plan, metrics: metrics, width: width, edges: edges, leading: leading, fold: fold)
            } else {
                mapHeader(plan: plan, metrics: metrics, edges: edges, width: width, height: 220, fold: fold)
                routeLine(metrics)
                    .frame(maxWidth: fold == nil ? .infinity : leading, alignment: .leading)
                    .padding(.horizontal, metrics.margin)
                HStack(alignment: .top, spacing: gap) {
                    wideLeading(plan: plan, metrics: metrics)
                        .frame(width: leading)
                    ScrollView {
                        options(plan: plan, metrics: metrics, firstTop: metrics.space(8))
                            .padding(.bottom, metrics.space(36))
                    }
                    .scrollIndicators(.hidden)
                    .overlay(alignment: .bottom) { fade(metrics.space(36)) }
                }
                .padding(.horizontal, metrics.margin)
            }
            VStack(spacing: 0) {
                crossfader(plan: plan, metrics: metrics)
                    .padding(.horizontal, 8)
                    .frame(width: leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: gap) {
                    backButton(metrics)
                        .frame(width: leading, alignment: .leading)
                    requestButton(metrics)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .anchorPreference(key: ShortOptionsAnchors.self, value: .top) {
                    metrics.size == .phoneLandscape ? [.buttons: $0] : [:]
                }
            }
            .padding(.horizontal, metrics.margin)
            .modifier(BoothFoot())
            .padding(.bottom, edges.bottom)
        }
        .overlayPreferenceValue(ShortOptionsAnchors.self) { anchors in
            if let top = anchors[.top], let buttons = anchors[.buttons] {
                GeometryReader { proxy in
                    let y = proxy[top].y
                    let height = max(0, proxy[buttons].y - 12 - y)
                    shortOptions(plan: plan, metrics: metrics)
                        .frame(width: trailing, height: height)
                        .padding(.trailing, metrics.margin)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .offset(y: y)
                }
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
    }

    /// The cue rows set the columns' height. The options scroll beside them and a tap on Up Next
    /// opens its details below the cues. If the rows run out of room at large text sizes, scroll the
    /// leading column while End, the options and the bottom controls keep their places.
    private func shortWide(
        plan: BoothPlan, metrics: BoothMetrics, width: CGFloat, edges: Edges, leading: CGFloat, fold: MapRect?
    ) -> some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    mapHeader(
                        plan: plan, metrics: metrics, edges: edges, width: width, height: proxy.size.height,
                        fold: fold, inSafeArea: true
                    )
                }
                .frame(minHeight: metrics.shortMapMinimum)
                routeLine(metrics)
                    .frame(maxWidth: fold == nil ? .infinity : leading, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, metrics.margin)
                playing(plan: plan, metrics: metrics, gap: metrics.space(18), scrollsDetails: true)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .anchorPreference(key: ShortOptionsAnchors.self, value: .top) { [.top: $0] }
                    .padding(.horizontal, metrics.margin)
            }
            VStack(spacing: 0) {
                mapHeader(
                    plan: plan, metrics: metrics, edges: edges, width: width, height: metrics.shortMapMinimum,
                    fold: fold, inSafeArea: true
                )
                ScrollView {
                    routeLine(metrics)
                    widePlaying(plan: plan, metrics: metrics, dropping: 0)
                        .padding(.bottom, metrics.space(24))
                }
                .scrollIndicators(.hidden)
                .overlay(alignment: .bottom) { fade(metrics.space(24), solid: 0.35) }
                .frame(width: leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .anchorPreference(key: ShortOptionsAnchors.self, value: .top) { [.top: $0] }
                .padding(.horizontal, metrics.margin)
                .padding(.bottom, metrics.space(12))
            }
        }
        .padding(.bottom, metrics.shortCueClearance)
    }

    private func shortOptions(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        ScrollView {
            options(plan: plan, metrics: metrics, firstTop: 0)
                .padding(.bottom, metrics.space(24))
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .bottom) { fade(metrics.space(24)) }
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(-1)
    }

    /// In a tall two-column window, leave off the whole note and then the technique and rating if
    /// necessary to clear the fader (docs/design/booth.md, the long-title gate). Tapping Up Next
    /// opens the full cue sheet in the scrolling column, which also serves accessibility sizes.
    @ViewBuilder
    private func wideLeading(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        if scrollsTogether || isNoteExpanded {
            scrollingPlaying(plan: plan, metrics: metrics)
        } else {
            ViewThatFits(in: .vertical) {
                widePlaying(plan: plan, metrics: metrics, dropping: 0)
                widePlaying(plan: plan, metrics: metrics, dropping: 1)
                widePlaying(plan: plan, metrics: metrics, dropping: 2)
                // Not even the title and the cues fit under Now: everything, scrolling.
                scrollingPlaying(plan: plan, metrics: metrics)
            }
        }
    }

    /// The cue sheet scrolls clear of the controls when its full text needs more height.
    private func scrollingPlaying(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        ScrollView {
            widePlaying(plan: plan, metrics: metrics, dropping: 0)
                .padding(.bottom, metrics.space(36))
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .bottom) { fade(metrics.space(24), solid: 0.35) }
        .padding(.bottom, 12)
    }

    private func widePlaying(plan: BoothPlan, metrics: BoothMetrics, dropping: Int) -> some View {
        playing(plan: plan, metrics: metrics, gap: metrics.space(18), dropping: dropping)
            .padding(.top, metrics.space(8))
            .padding(.bottom, metrics.space(8))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The options fade into black over the bottom of their scroll view.
    /// - Parameter solid: the share of the fade, at its foot, that's black throughout.
    private func fade(_ height: CGFloat, solid: CGFloat = 0) -> some View {
        LinearGradient(
            stops: [
                .init(color: Color.boothBlack.opacity(0), location: 0),
                .init(color: Color.boothBlack, location: 1 - solid),
                .init(color: Color.boothBlack, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - The tabletop: an iPhone Duo half open on the table

    /// What the hinge and the fold ask for now, before it has held (`settle`).
    private func readPosture(size: CGSize) -> BoothFold.Posture {
        guard BoothTabletop.isEnabled else { return .flat }
        var hinge = hinge
        var line = foldLine
        #if DEBUG
        if let forced = BoothTabletop.forcedReading(size: size) {
            hinge = isForcedHingeOpen ? forced.hinge : nil
            line = forced.line
        }
        #endif
        return BoothFold.posture(hinge: hinge, line: line, window: MapSize(width: size.width, height: size.height))
    }

    /// Booth takes the hinge's posture once it has held 300ms, so a wobble doesn't flip the layout, and
    /// crossfades to it (at once under Reduce Motion). The first reading, as Booth opens, is taken as it is.
    private func settle(_ read: BoothFold.Posture) async {
        guard hasSettledPosture else {
            posture = read
            #if DEBUG
            if BoothTabletop.forced != nil { hasSettledPosture = true }
            #endif
            if hasReadHinge { hasSettledPosture = true }
            return
        }
        guard read != posture else { return }
        try? await Task.sleep(for: BoothFold.settle)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : Motion.standard.animation(reduceMotion: false)) {
            posture = read
        }
    }

    /// The tabletop (docs/design/booth.md, Tabletop): the upper half stands like a monitor, Now and Up Next
    /// read from a step back; the lower half lies flat under the hands, the options leading and Mixed In,
    /// Back and Request trailing, away from the hinge. The fold between them is plain black.
    private func tabletop(plan: BoothPlan, metrics: BoothMetrics, fold: MapRect, size: CGSize) -> some View {
        let parts = BoothFold.Tabletop(window: MapSize(width: size.width, height: size.height), fold: fold)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                topBar(metrics, showsStrip: true)
                    .padding(.horizontal, metrics.margin)
                // Fits whole, or shrinks its titles; at the largest text sizes it scrolls rather than cut.
                ViewThatFits(in: .vertical) {
                    standing(plan: plan, metrics: metrics, nowWidth: parts.now.width)
                    ScrollView {
                        standing(plan: plan, metrics: metrics, nowWidth: parts.now.width)
                    }
                    .scrollIndicators(.hidden)
                }
                // One region a little above the middle of the room between the strip and the fold, a monitor
                // that was composed, not a list that ran out at the top (the reshoot gate's fix 2). Scrolling,
                // it fills the room from the top.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: .leading, vertical: .boothStanding))
            }
            .frame(width: size.width, height: parts.standing.height, alignment: .top)
            .clipped()
            // The fold: nothing on it, nothing across it.
            Color.boothBlack
                .frame(height: fold.height)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    routeLine(metrics)
                        .padding(.leading, metrics.margin)
                    ScrollView {
                        // The standing half carries Up Next. The pick below keeps its place in the list.
                        options(
                            plan: booth.planBeforePick, metrics: metrics, firstTop: 0,
                            pick: booth.night?.upNext?.songID
                        )
                        .padding(.leading, metrics.margin)
                        // A gutter before the controls' column, so a band's word never runs into Back.
                        .padding(.trailing, 24)
                        .padding(.top, 10)
                        // The last row scrolls clear of the home indicator.
                        .padding(.bottom, 56)
                    }
                    .scrollIndicators(.hidden)
                    // The list fades to black over its last 24pt rather than cutting a row.
                    .overlay(alignment: .bottom) { fade(24) }
                }
                .frame(width: parts.options.width)
                tabletopControls(plan: plan, metrics: metrics, width: parts.controls.width)
                    .frame(width: parts.controls.width)
            }
            .frame(width: size.width, height: parts.flat.height, alignment: .top)
            .clipped()
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .animation(nowMove, value: booth.night?.now)
        .animation(upNextMove, value: booth.night?.upNext)
    }

    /// The standing half's region: Now in the leading 52%, Up Next in the trailing 48%, their heads on one
    /// baseline, and at least 32pt from the end of Now's words to Up Next's star. It's as tall as a full Up
    /// Next at the current text size whether or not there is one (`BoothUpNextRoom`), so Now stays where it
    /// is as Up Next comes and goes, and as Up Next's whole note opens under it (a tap on the pick's row
    /// below). Nothing here is a button.
    private func standing(plan: BoothPlan, metrics: BoothMetrics, nowWidth: Double) -> some View {
        let upNextInset: CGFloat = 12
        // Up Next's star sits at 30% of its gutter: its leading edge, from the column's start.
        let starEdge = upNextInset + metrics.gutter * 0.3 - metrics.star(9) / 2
        return ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
            BoothUpNextRoom(metrics: metrics)
                // The region's place is the room's, so a note opened under Up Next grows down from it and Now
                // stays put (the 10pt either side, below, counted as the region's own guide would).
                .alignmentGuide(.boothStanding) { ($0.height + 20) * 0.38 - 10 }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Group {
                    if let nowID = plan.nowID, let now = library.song(nowID) {
                        BoothNowBlock(song: now, metrics: metrics)
                            .id(booth.night?.now)
                            .transition(nowTransition)
                    }
                }
                .padding(.leading, metrics.margin)
                // 32pt clear before Up Next's star: Now's title shrinks to 85% before it closes the gap, then
                // takes more lines (the reshoot gate's fix 3).
                .padding(.trailing, max(0, 32 - starEdge))
                .frame(width: nowWidth, alignment: .topLeading)
                Group {
                    if let next = booth.night?.upNext, let song = library.song(next.songID), let nowID = plan.nowID {
                        let link = plan.upNextLink
                        BoothUpNextBlock(
                            song: song, link: link,
                            untried: link == nil ? booth.untriedCheck(from: nowID, to: song.id, plan: plan) : nil,
                            isOnRoute: next.source == .route && booth.night?.request != nil,
                            metrics: metrics, isStanding: true, isNoteExpanded: $isNoteExpanded
                        )
                        .id(next.songID)
                        .transition(upNextTransition)
                    } else {
                        Text(.boothPickNext)
                            .font(.booth(metrics.cues))
                            .foregroundStyle(Color.boothInk2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, metrics.gutter)
                            // Its top level with Now's label, as Up Next's head would be.
                            .alignmentGuide(.firstTextBaseline) { $0[.top] + (metrics.label * 0.95).rounded() }
                            .accessibilityIdentifier("booth.pickNext")
                            .transition(Self.pickNextTransition)
                    }
                }
                .padding(.leading, upNextInset)
                .padding(.trailing, metrics.margin)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .padding(.vertical, 10)
        .allowsHitTesting(false)
    }

    /// The flat half's trailing 38%: the fader above Back and Request, all at the edge nearest the
    /// DJ, away from the hinge. Narrower than 220pt, Back and Request are their glyphs.
    private func tabletopControls(plan: BoothPlan, metrics: BoothMetrics, width: Double) -> some View {
        let glyphsOnly = barGlyphsOnly || width < 220
        // At the largest text sizes in a short half, the column scrolls, so Request is never cut off.
        return ViewThatFits(in: .vertical) {
            tabletopControlStack(plan: plan, metrics: metrics, width: width, glyphsOnly: glyphsOnly)
            ScrollView {
                tabletopControlStack(plan: plan, metrics: metrics, width: width, glyphsOnly: glyphsOnly)
            }
            .scrollIndicators(.hidden)
        }
        .modifier(BoothFoot())
    }

    private func tabletopControlStack(plan: BoothPlan, metrics: BoothMetrics, width: Double, glyphsOnly: Bool) -> some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            crossfader(plan: plan, metrics: metrics)
                .frame(width: max(1, width - 24))
            HStack(spacing: 0) {
                backButton(metrics, glyphsOnly: glyphsOnly, wordAlone: true)
                // At least 16pt between Back and Request.
                Spacer(minLength: 16)
                requestButton(metrics, glyphsOnly: glyphsOnly)
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
    }

    // MARK: - The map, End and the clock

    private func mapHeader(
        plan: BoothPlan, metrics: BoothMetrics, edges: Edges, width: CGFloat, height: CGFloat,
        fold: MapRect? = nil, inSafeArea: Bool = false, underlap: CGFloat = 0
    ) -> some View {
        ZStack(alignment: .top) {
            if let night = booth.night {
                nightListButton(count: night.played.count) {
                    BoothMapBand(
                        night: night, plan: plan, motion: faderMotion, size: CGSize(width: width, height: height),
                        underlap: underlap
                    )
                }
            }
            topBar(metrics)
                .padding(.horizontal, metrics.margin)
                .padding(.top, mapControlsTop(edges, inSafeArea: inSafeArea))
            if let fold {
                Color.boothBlack
                    .frame(width: fold.width, height: height)
                    .position(x: fold.midX, y: height / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: width, height: height)
        .padding(.top, inSafeArea ? 0 : -edges.safeTop)
    }

    private func mapControlsTop(_ edges: Edges, inSafeArea: Bool) -> CGFloat {
        #if os(macOS)
        return edges.top + edges.safeTop
        #else
        return inSafeArea ? 0 : max(2, edges.top)
        #endif
    }

    private func topBar(_ metrics: BoothMetrics, showsStrip: Bool = false) -> some View {
        HStack(spacing: 12) {
            Button {
                if booth.night?.played.isEmpty == false { isEnding = true } else { endNight() }
            } label: {
                Text(.boothEnd)
                    .font(.booth(metrics.small))
                    .foregroundStyle(Color.boothInk2)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(".", modifiers: .command)
            .accessibilityIdentifier("booth.end")
            if showsStrip {
                let night = BoothConstellation.make(night: booth.night, library: library)
                nightListButton(count: night.stars.count) {
                    ScrollView(.horizontal) {
                        BoothConstellation(
                            stars: night.stars, lines: night.lines, spacing: metrics.space(28),
                            starSize: metrics.space(6), nowSize: metrics.space(10), height: 44, reveal: reveal
                        )
                    }
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(.trailing)
                    .scrollDisabled(true)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                Spacer(minLength: 12)
            }
            clock(metrics)
        }
        .frame(minHeight: 44)
    }

    /// Tap the map or tabletop strip for the whole night, where Back can go further.
    private func nightListButton<Label: View>(count: Int, @ViewBuilder label: () -> Label) -> some View {
        Button {
            isNightListShown = true
        } label: {
            label()
                .background(Color.boothBlack)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .accessibilityLabel(Text(.boothSpokenConstellation(String(localized: .boothEndSongs(count)))))
        .accessibilityIdentifier("booth.constellation")
    }

    /// The time, in place of the hidden status bar.
    private func clock(_ metrics: BoothMetrics) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: BoothText.clock(context.date))
                .font(.booth(metrics.small))
                .monospacedDigit()
                .foregroundStyle(Color.boothInk2)
                .fixedSize()
        }
    }

    /// The path line while a request is open: plain text on black, no box. The path glyph, "Path to
    /// **Levels**, 3 hops" (the song in `boothInk` semibold, the rest `boothInk2`), and ✕ (`ink3`, a 44pt
    /// target).
    @ViewBuilder
    private func routeLine(_ metrics: BoothMetrics) -> some View {
        if let request = booth.night?.request, let song = library.song(request.songID) {
            HStack(alignment: .center, spacing: metrics.space(10)) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.booth(metrics.small))
                    .foregroundStyle(Color.boothInk2)
                    .accessibilityHidden(true)
                routeText(request, title: song.display.title, metrics: metrics)
                    .font(.booth(metrics.small))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("booth.route.line")
                Button {
                    booth.dropRequest()
                } label: {
                    Image(systemName: "xmark")
                        .font(.booth((metrics.small * 0.88).rounded(), weight: .semibold))
                        .foregroundStyle(metrics.increasedContrast ? Color.boothInk2 : Color.ink3)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(.boothRouteClear))
                .help(Text(.boothRouteClear))
                .accessibilityIdentifier("booth.route.clear")
                Spacer(minLength: 0)
            }
            .padding(.leading, metrics.gutter)
            .transition(.opacity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("booth.route")
        }
    }

    /// "Path to Levels, 3 hops, 1 untried" with the song picked out, or "Path to Levels" while it's found.
    private func routeText(_ request: BoothNight.Request, title: String, metrics: BoothMetrics) -> Text {
        let whole = request.hops.map { hops in
            String(localized: .boothRoute(title, hopsText(hops: hops, path: request.path ?? [])))
        } ?? String(localized: .boothRouteFinding(title))
        var text = AttributedString(whole)
        // Resolved colours, so the audit reads what's drawn (`BoothBandLine`).
        text.foregroundColor = Color(Color.boothInk2.resolve(in: environment))
        if let range = text.range(of: title) {
            text[range].foregroundColor = Color(Color.boothInk.resolve(in: environment))
            text[range].font = .booth(metrics.small, weight: .semibold)
        }
        return Text(text)
    }

    /// "3 hops", or "3 hops, 1 untried".
    private func hopsText(hops: Int, path: [String]) -> String {
        let count = String(localized: .boothRouteHops(hops))
        let untried = zip(path, path.dropFirst()).filter { library.graph.bestEdge(from: $0, to: $1) == nil }.count
        return untried > 0 ? String(localized: .boothRouteHopsUntried(count, untried)) : count
    }

    // MARK: - Now, Up Next, Mixed In

    /// Now, then Up Next, with as much of the technique and note as the column can show. `isProbe`: one of the
    /// narrow layout's measuring copies (`narrowPlayingProbe`).
    private func playing(
        plan: BoothPlan, metrics: BoothMetrics, gap: CGFloat, dropping: Int = 0, scrollsDetails: Bool = false,
        isProbe: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let nowID = plan.nowID, let now = library.song(nowID) {
                BoothNowBlock(song: now, metrics: metrics)
                    .id(booth.night?.now)
                    .transition(nowTransition)
            }
            upNext(plan: plan, metrics: metrics, dropping: dropping, scrollsDetails: scrollsDetails, isProbe: isProbe)
                .padding(.top, gap)
        }
        .animation(nowMove, value: booth.night?.now)
        .animation(upNextMove, value: booth.night?.upNext)
    }

    /// Mixed In swaps the words in sequence (art-bar.md, 8; art-gaps 17): the old Now, the old Up Next and the
    /// old options fade out where they are, gone by `mixedInOut`, and only then does anything move into their
    /// place. The new Now rises from Up Next's place, the options move up and the new ones fade in, and "Pick
    /// what's next" waits until the new Now has risen past its line (`pickNextTransition`). Nothing reaches a
    /// line while it's still drawn.
    private static let mixedInOut = 0.15

    /// Mixed In: once the old Now has faded out where it stands, the new one rises from Up Next's place. Back
    /// runs it in reverse. Reduce Motion swaps them in sequence without the rise.
    private var nowTransition: AnyTransition {
        guard !reduceMotion else { return Self.swap }
        return booth.lastMove != .back
            ? .asymmetric(
                // The rise is `nowMove`'s, which waits for the old words; the new Now shows as it starts to rise.
                insertion: .move(edge: .bottom)
                    .combined(with: .opacity.animation(.easeOut(duration: 0.12).delay(Self.mixedInOut))),
                removal: .opacity.animation(.easeOut(duration: Self.mixedInOut))
            )
            : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .move(edge: .bottom).combined(with: .opacity))
    }

    /// A pick swaps in 17's order too: "Pick what's next" (or the Up Next it replaces) fades out where it stands,
    /// gone by `mixedInOut`, while the old options fade out (`listKey`); then Up Next lifts the last `pickLift`
    /// into its slot from the options below, showing as it starts, and the options come back under it. On Mixed In
    /// the old Up Next fades out the same way while the new Now waits, then rises from its place (`nowTransition`);
    /// an Up Next the route brings in then waits until the new Now has risen past it (0.3 s, as "Pick what's
    /// next" does). Back brings it down from Now again.
    private var upNextTransition: AnyTransition {
        guard !reduceMotion else { return Self.swap }
        switch booth.lastMove {
        case .back:
            return .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .move(edge: .bottom).combined(with: .opacity))
        case .forward, .pick:
            let wait = booth.lastMove == .pick ? Self.mixedInOut : 0.3
            return .asymmetric(
                // The lift is `upNextMove`'s, which waits for the old words.
                insertion: AnyTransition.offset(y: Self.pickLift)
                    .combined(with: .opacity.animation(.easeOut(duration: 0.12).delay(wait))),
                removal: .opacity.animation(.easeOut(duration: Self.mixedInOut))
            )
        }
    }

    /// How far a pick lifts into Up Next's slot: less than the gap over the options (26pt at the default size), so it
    /// never reaches their first row.
    private static let pickLift: CGFloat = 16

    /// How Up Next moves when it changes: Booth's spring, which on a pick (and on Mixed In, where `nowMove` leads)
    /// waits until the old words have faded out.
    private var upNextMove: Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        let spring = Animation.spring(response: 0.35, dampingFraction: 0.85)
        return booth.lastMove == .back ? spring : spring.delay(Self.mixedInOut)
    }

    /// On a pick the options' list makes room for the taller Up Next while it's out of sight: once the old list has
    /// faded out (`mixedInOut`) it moves down at once, before the new one fades in. Moving down under a fade it
    /// would cross Up Next's lines.
    private var pickListMove: Animation? {
        guard booth.lastMove == .pick else { return nil }
        return .linear(duration: 0.01).delay(Self.mixedInOut)
    }

    /// The options' list as one piece: a new Now or (outside the tabletop, where the pick stays in the list) a new
    /// Up Next is a new list, swapped in sequence.
    private func listKey(_ plan: BoothPlan, keepsPick: Bool) -> String {
        "\(plan.nowID ?? "")|\(keepsPick ? "" : booth.night?.upNext?.songID ?? "")"
    }

    /// How Now and Up Next move when Now changes: Booth's spring, which on Mixed In waits until the old words have
    /// faded out (`mixedInOut`).
    private var nowMove: Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        let spring = Animation.spring(response: 0.4, dampingFraction: 0.85)
        return booth.lastMove == .forward ? spring.delay(Self.mixedInOut) : spring
    }

    /// "Pick what's next" fades in once the new Now has risen past its line: the Now's rise starts at
    /// `mixedInOut` and has cleared it by 0.3 s (its spring is 90% there 0.2 s in).
    private static let pickNextTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeIn(duration: 0.15).delay(0.3)),
        removal: .opacity.animation(.easeOut(duration: mixedInOut))
    )

    /// On Mixed In the options' list moves up into the room the old Up Next leaves only once it has faded out.
    private var listMove: Animation? {
        guard booth.lastMove == .forward else { return nil }
        let move: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85)
        return move.delay(Self.mixedInOut)
    }

    /// Up Next, or with nothing picked one line, "Pick what's next" (28pt, `boothInk2`), and the options rise.
    @ViewBuilder
    private func upNext(
        plan: BoothPlan, metrics: BoothMetrics, dropping: Int, scrollsDetails: Bool, isProbe: Bool = false
    ) -> some View {
        if let next = booth.night?.upNext, let song = library.song(next.songID), let nowID = plan.nowID {
            let link = plan.upNextLink
            BoothUpNextBlock(
                song: song, link: link,
                untried: link == nil ? booth.untriedCheck(from: nowID, to: song.id, plan: plan) : nil,
                isOnRoute: next.source == .route && booth.night?.request != nil,
                metrics: metrics, dropping: dropping, scrollsDetails: scrollsDetails, isNoteExpanded: $isNoteExpanded
            )
            // Not on the narrow layout's measuring copies: bound there too, Up Next at AX3 left nothing off and its
            // note ran into the fade (BoothTests.testUpNextEndsAboveTheFadeAtAccessibilitySizes, 3 of 3).
            .modifier(UpNextFocus(isFocused: isProbe ? nil : $isUpNextFocused))
            .id(next.songID)
            .transition(upNextTransition)
        } else {
            Text(.boothPickNext)
                .font(.booth(metrics.cues))
                .foregroundStyle(Color.boothInk2)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                .padding(.leading, metrics.timeColumn)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("booth.pickNext")
                .transition(Self.pickNextTransition)
        }
    }

    /// VoiceOver hears the new Now after Mixed In: Now and Up Next changed under the finger without a word
    /// (VoiceOver pass, 2026-11-25).
    private func announceNow() {
        guard let id = booth.night?.nowID, let song = library.song(id) else { return }
        AccessibilityNotification.Announcement(
            String(localized: .boothSpokenNow(song.display.title, song.display.artists))
        ).post()
    }

    private func crossfader(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        let night = booth.night
        let next = night?.upNext.flatMap { library.song($0.songID) }
        let link = plan.upNextLink
        let nowKey = booth.nowPlayedKey ?? plan.nowID.flatMap { library.song($0) }?.effectiveKey
        let pick = night.flatMap { night in
            night.upNext.map { BoothCrossfader.Pick(nightID: night.id, now: night.now, next: $0) }
        }
        return BoothCrossfader(
            from: nowKey, to: link?.nextKey ?? next?.effectiveKey, pick: next == nil ? nil : pick,
            metrics: metrics, motion: faderMotion
        ) { pick in
            // The Live Activity, Back or a new pick may have changed the night while the cap was moving.
            guard let night = booth.night, night.id == pick.nightID, night.now == pick.now,
                  night.upNext == pick.next, library.song(pick.next.songID) != nil else { return }
            booth.mixIn()
            announceNow()
        }
    }

    // MARK: - Options

    /// The set's next song, then proven mixes and guesses, in one list (docs/design/booth.md, v3.1).
    /// - Parameter firstTop: the space over the first option.
    /// - Parameter pick: Up Next, kept in its place in its group and marked (the tabletop's flat half, with
    ///   `booth.planBeforePick`); a tap on it does what a tap on Up Next does (`openPick`).
    private func options(
        plan: BoothPlan, metrics: BoothMetrics, firstTop: CGFloat, pick: String? = nil
    ) -> some View {
        let couldWork = Array(booth.couldWork(plan).prefix(BoothPlan.couldWorkLimit))
        // One list per Now and Up Next (`listKey`): Mixed In and a pick fade the old options out where they are, then
        // the new ones in, so no row's words cross another's (art-gaps 17).
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                if let next = plan.setNext, let song = library.song(next.songID) {
                    let isPick = next.songID == pick
                    BoothOptionRow(
                        song: song, link: next.link, prediction: nil, metrics: metrics, isKeyed: keyedOption == next.songID,
                        isSet: true, isPick: isPick
                    ) {
                        if isPick {
                            openPick(next.link)
                        } else {
                            choose(next.songID, slotID: next.item.itemID, source: .set, keepsPick: pick != nil)
                        }
                    }
                    .accessibilityIdentifier(isPick ? "booth.option.upNext" : "booth.option.set")
                }
                if !plan.proven.isEmpty {
                    ForEach(plan.proven) { link in
                        if let song = library.song(link.songID) {
                            let isPick = link.songID == pick
                            BoothOptionRow(
                                song: song, link: link, prediction: nil, metrics: metrics, isKeyed: keyedOption == link.songID,
                                isPick: isPick
                            ) {
                                if isPick {
                                    openPick(link)
                                } else {
                                    choose(link.songID, source: .proven, keepsPick: pick != nil)
                                }
                            }
                            .accessibilityIdentifier(isPick ? "booth.option.upNext" : "booth.option.proven")
                        }
                    }
                }
                if !couldWork.isEmpty {
                    ForEach(couldWork) { prediction in
                        if let song = library.song(prediction.songID) {
                            let isPick = prediction.songID == pick
                            BoothOptionRow(
                                song: song, link: nil, prediction: prediction, metrics: metrics,
                                isKeyed: keyedOption == prediction.songID,
                                isPick: isPick
                            ) {
                                if isPick {
                                    openPick(nil)
                                } else {
                                    choose(prediction.songID, source: .predicted, keepsPick: pick != nil)
                                }
                            }
                            .accessibilityIdentifier(isPick ? "booth.option.upNext" : "booth.option.predicted")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(listKey(plan, keepsPick: pick != nil))
            .transition(Self.swap)
        }
        .padding(.top, firstTop)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Where the options share a scroll view with Now and Up Next (accessibility sizes), they wait to move up too.
        .animation(listMove ?? (reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.25)), value: booth.night?.nowID)
        .animation(pickListMove ?? (reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85)), value: booth.night?.upNext)
    }

    /// An option tapped: it's Up Next. Outside the tabletop the options are a new list after a pick (`listKey`), so the
    /// row VoiceOver was on goes with the old one and its focus with it (the 1.1 code review): VoiceOver moves to Up
    /// Next once it has shown, after the old words fade out (`mixedInOut`) and its own fade in, with the motion as it
    /// was. On the tabletop the pick keeps its row, and VoiceOver stays on it.
    private func choose(_ songID: String, slotID: String? = nil, source: BoothNight.Source, keepsPick: Bool) {
        let before = booth.night?.upNext
        booth.choose(songID, slotID: slotID, source: source)
        guard voiceOver, !keepsPick, booth.night?.upNext != before else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.mixedInOut + 0.2))
            isUpNextFocused = true
        }
    }

    /// Up Next tapped where it stands among the tabletop's options: what a tap on Up Next does, its whole
    /// note opening, on the standing half, where the note shows once. With no note there's nothing to open.
    private func openPick(_ link: BoothPlan.Link?) {
        guard let note = link?.notes.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty else { return }
        withAnimation(Motion.standard.animation(reduceMotion: reduceMotion)) { isNoteExpanded.toggle() }
    }

    // MARK: - Back and Request

    /// Back: `arrow.uturn.backward` and the word, `boothInk2`, no fill. For 5 seconds after Mixed In its own
    /// words read "Back to brand new chanel$" (the title truncating), swapping in sequence (art-bar.md, 8).
    /// With nothing to take back it stays where it is in `ink3` (4.6:1, where the system's disabled dimming
    /// measured 1.9:1) and does nothing.
    /// - Parameter wordAlone: the tabletop's Back, "Back" on one line; the song it takes back is in its
    ///   VoiceOver label and its tooltip.
    private func backButton(_ metrics: BoothMetrics, glyphsOnly: Bool? = nil, wordAlone: Bool = false) -> some View {
        let canGoBack = booth.night?.canGoBack == true
        let to = booth.backPill.flatMap { pill in library.song(pill.songID).map { (id: pill.id, title: $0.display.title) } }
        let glyphsOnly = glyphsOnly ?? barGlyphsOnly
        return Button {
            if canGoBack { booth.back() }
        } label: {
            HStack(spacing: metrics.space(8)) {
                Image(systemName: "arrow.uturn.backward")
                    .accessibilityHidden(true)
                if !glyphsOnly {
                    ZStack(alignment: .leading) {
                        if let to, !wordAlone {
                            // "Back to <title>" only when all of it fits on one line; else "Back", and the
                            // song is in the VoiceOver label and the tooltip (never "Back to…" with no title).
                            ViewThatFits(in: .horizontal) {
                                Text(.boothBackTo(to.title))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                Text(.boothBack)
                                    .lineLimit(1)
                            }
                            .id(to.id)
                            .transition(Self.swap)
                        } else {
                            Text(.boothBack)
                                .lineLimit(1)
                                .transition(Self.swap)
                        }
                    }
                }
            }
            .font(.booth(metrics.controlsText, weight: .medium))
            .foregroundStyle(canGoBack ? Color.boothInk2 : Color.ink3)
            .offset(y: metrics.size == .phone ? 6 : 0)
            .frame(minWidth: metrics.barTarget.width, minHeight: metrics.barTarget.height, alignment: .leading)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: 0.3), value: booth.backPill)
        }
        .buttonStyle(.plain)
        .keyboardShortcut("z", modifiers: .command)
        .accessibilityLabel(to.map { Text(.boothBackTo($0.title)) } ?? Text(.boothBack))
        // Voice Control answers to "Back" too, which is all it shows when the song's name won't fit.
        .accessibilityInputLabels(to.map { [Text(.boothBack), Text(.boothBackTo($0.title))] } ?? [Text(.boothBack)])
        .help(to.map { Text(.boothBackTo($0.title)) } ?? Text(.boothBack))
        .accessibilityHidden(!canGoBack)
        .accessibilityIdentifier("booth.back")
    }

    /// Words swap in sequence: the old fades out before the new fades in, so no frame shows both.
    private static let swap = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeIn(duration: 0.15).delay(0.15)),
        removal: .opacity.animation(.easeOut(duration: 0.15))
    )

    /// Request: the word and `magnifyingglass`, `boothInk`, no fill. It's brighter than Back because it's
    /// used more, and that's the whole difference.
    private func requestButton(_ metrics: BoothMetrics, glyphsOnly: Bool? = nil) -> some View {
        let glyphsOnly = glyphsOnly ?? barGlyphsOnly
        return Button {
            isRequesting = true
        } label: {
            HStack(spacing: metrics.space(8)) {
                if !glyphsOnly {
                    Text(.boothRequest)
                        .lineLimit(1)
                        .fixedSize()
                }
                Image(systemName: "magnifyingglass")
                    .accessibilityHidden(true)
            }
            .font(.booth(metrics.controlsText, weight: .medium))
            .foregroundStyle(Color.boothInk)
            .offset(y: metrics.size == .phone ? 6 : 0)
            .frame(minWidth: metrics.barTarget.width, minHeight: metrics.barTarget.height, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("f", modifiers: .command)
        .accessibilityLabel(Text(.boothRequest))
        .help(Text(.boothRequest))
        .accessibilityIdentifier("booth.request")
    }

    // MARK: - The empty state

    private func empty(_ metrics: BoothMetrics) -> some View {
        VStack(spacing: 0) {
            topBar(metrics)
            VStack(alignment: .leading, spacing: 20) {
                Text(.boothEmpty)
                    .font(.booth(metrics.upNext, weight: .bold))
                    .foregroundStyle(Color.boothInk)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
                BoothSearch(metrics: metrics, hint: .boothStartHint, onPick: { booth.begin(with: $0) }, showsRecentNights: true)
            }
            .frame(maxWidth: 640)
        }
        .padding(.horizontal, metrics.margin)
        .frame(maxWidth: .infinity)
        // A container, so its name stays its own: on a plain stack it named every element inside, the search
        // field too.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("booth.empty")
    }

    // MARK: - End, and the Mac's keys

    /// What Now says about Request's results, as From does in Into: its genre families, or its links' when it
    /// has none (`IntoContext`). Empty with nothing on.
    private func nowContext(_ plan: BoothPlan) -> IntoContext {
        guard let nowID = plan.nowID, let now = library.song(nowID) else { return IntoContext(families: []) }
        let linked = (library.graph.outEdges(nowID).map(\.to) + library.graph.inEdges(nowID).map(\.from))
            .compactMap { library.song($0) }
        return IntoContext(from: now, linked: linked)
    }

    /// End Night: Booth closes with the night still drawn, and the night ends once it's gone, so the
    /// closing cover never flashes the empty state. Closing the cover takes the end sheet with it.
    private func endNight() {
        onClose()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            booth.endNight()
        }
    }

    #if os(macOS)
    /// Every option, top to bottom, for ↑ and ↓.
    private func optionIDs(_ plan: BoothPlan) -> [String] {
        (plan.setNext.map { [$0.songID] } ?? []) + plan.proven.map(\.songID) + booth.couldWork(plan).map(\.songID)
    }

    private func moveKey(_ step: Int, plan: BoothPlan) -> KeyPress.Result {
        let ids = optionIDs(plan)
        guard !ids.isEmpty else { return .ignored }
        let current = keyedOption.flatMap { ids.firstIndex(of: $0) }
        let next = current.map { min(max($0 + step, 0), ids.count - 1) } ?? (step > 0 ? 0 : ids.count - 1)
        keyedOption = ids[next]
        return .handled
    }

    private func chooseKeyed(plan: BoothPlan) -> KeyPress.Result {
        guard let id = keyedOption, optionIDs(plan).contains(id) else { return .ignored }
        if let next = plan.setNext, next.songID == id {
            booth.choose(id, slotID: next.item.itemID, source: .set)
        } else if plan.proven.contains(where: { $0.songID == id }) {
            booth.choose(id, source: .proven)
        } else {
            booth.choose(id, source: .predicted)
        }
        keyedOption = nil
        return .handled
    }
    #endif
}

/// The short options span from the visible cue sheet's top to just above the buttons.
private enum ShortOptionsAnchors: PreferenceKey {
    enum Edge { case top, buttons }
    typealias Value = [Edge: Anchor<CGPoint>]

    static var defaultValue: Value { [:] }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        value.merge(nextValue()) { first, _ in first }
    }
}

private extension VerticalAlignment {
    /// A little above the middle: what's placed by it takes 38% of the room it doesn't fill above it and 62%
    /// below, as the art director's mock of the tabletop's standing half has it
    /// (shots/duo-tabletop/ad-mock-standing-centred.png).
    enum BoothStanding: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context.height * 0.38
        }
    }

    static let boothStanding = VerticalAlignment(BoothStanding.self)
}

/// Booth's controls, Mixed In, Back and Request: a container VoiceOver walks into, named so the UI tests
/// know it. Nothing behind it but the night.
private struct BoothFoot: ViewModifier {
    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilitySortPriority(10)
            .accessibilityIdentifier("booth.foot")
    }
}

/// VoiceOver's focus on Up Next after a pick (`BoothScreen.choose`), on the Up Next that's drawn and on no copy of it.
private struct UpNextFocus: ViewModifier {
    let isFocused: AccessibilityFocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let isFocused {
            content.accessibilityFocused(isFocused)
        } else {
            content
        }
    }
}
