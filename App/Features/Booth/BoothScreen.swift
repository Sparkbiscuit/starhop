import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Booth (docs/design/booth.md): the screen beside the controller on the night. A star chart's page, not a
/// dashboard: type on black, grouped by space, each song led by its star in the gutter. Now (its star
/// ringed), Up Next (the song picked to mix into, with how), and the options: In the Set, Proven, Could
/// Work. Back and Request are words with their glyphs; Mixed In is the hop itself, Now's star to Up Next's
/// on a gold arc. End is top leading, and the night so far draws a constellation across the top beside the
/// clock. No card, border, rail, chip, capsule, divider or surface anywhere (art-bar.md, rule 16).
///
/// iPhone portrait is one column with Now and Up Next pinned and the options scrolling under them; iPhone
/// and iPad landscape, and a Mac window wider than 900pt, are two columns, Now and Up Next leading with
/// Mixed In at that column's foot, the options trailing with Request at theirs. iPad portrait is the iPhone
/// layout at 1.25 times. At accessibility text sizes everything scrolls together, so nothing in Now or Up
/// Next is cut. An iPhone Duo half open is the tabletop (Now and Up Next standing, the options and Mixed In
/// flat under the hands) or the book (the two columns split at the fold), behind `BoothTabletop.isEnabled`.
///
/// Booth never makes sound: it stops any preview as it appears, and has no play buttons.
struct BoothScreen: View {
    /// Closes Booth: the cover on iOS, the window on the Mac.
    let onClose: () -> Void

    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.self) private var environment
    @ScaledMetric(relativeTo: .title) private var typeScale: CGFloat = 100
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    @State private var isRequesting = false
    @State private var isEnding = false
    @State private var isNightListShown = false
    @State private var isNoteExpanded = false
    /// The constellation's newest hop line, drawing in after Mixed In.
    @State private var reveal = 1.0
    /// How far Mixed In's arc has drawn: at rest it's whole, and Mixed In draws it again, star to star.
    @State private var hopDrawn = 1.0
    /// Mixed In's arc is drawing; Up Next moves into Now when it's done.
    @State private var isHopping = false
    /// The option the Mac's arrow keys are on.
    @State private var keyedOption: String?
    @FocusState private var isFocused: Bool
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
                    narrow(plan: plan, metrics: metrics, edges: edges)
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

        init(safeArea: EdgeInsets, metrics: BoothMetrics) {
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

    /// At accessibility sizes Back and Request are their glyphs, named for VoiceOver, so the hop keeps the
    /// middle of the row.
    private var barGlyphsOnly: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    /// One column: the top, Now and Up Next pinned, the options scrolling under them and fading into black
    /// over 40pt above the bottom row (Back, Mixed In, Request).
    private func narrow(plan: BoothPlan, metrics: BoothMetrics, edges: Edges) -> some View {
        VStack(spacing: 0) {
            topBar(metrics)
            routeLine(metrics)
            if scrollsTogether {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        playing(plan: plan, metrics: metrics, gap: metrics.space(30))
                        options(plan: plan, metrics: metrics, firstTop: metrics.space(30))
                    }
                    .padding(.top, metrics.space(8))
                    .padding(.bottom, metrics.space(40))
                    .padding(.horizontal, metrics.margin)
                }
                .scrollIndicators(.hidden)
                .overlay(alignment: .bottom) { fade(metrics.space(40)) }
                // Now's ring reaches past the gutter's star column into the margin: the scroll view runs
                // to the window's edges, so it doesn't clip the ring, and the words stay where they were.
                .padding(.horizontal, -metrics.margin)
            } else {
                // Pinned at its full height: the options' scroll view takes what's left, and never squeezes
                // the note to one line.
                playing(plan: plan, metrics: metrics, gap: metrics.space(30))
                    .padding(.top, metrics.space(8))
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    options(plan: plan, metrics: metrics, firstTop: metrics.space(30))
                        .padding(.bottom, metrics.space(40))
                }
                .scrollIndicators(.hidden)
                .overlay(alignment: .bottom) { fade(metrics.space(40)) }
            }
            HStack(spacing: 0) {
                backButton(metrics)
                    .frame(maxWidth: .infinity, alignment: .leading)
                hop(plan: plan, metrics: metrics, span: hopSpan(metrics, wide: false))
                requestButton(metrics)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .modifier(BoothFoot())
            .padding(.bottom, edges.bottom)
        }
        .padding(.horizontal, metrics.margin)
        .padding(.top, edges.top)
        .ignoresSafeArea(.container, edges: .bottom)
    }

    /// Two columns: Now and Up Next leading (half on iPhone, 55% on iPad and the Mac) with Mixed In at that
    /// column's foot and Back leading it, never over Up Next; the options trailing with Request at their
    /// foot. The night's strip and the path line run across the top, over both. On a Duo half open as a
    /// book, the columns split at the fold with nothing across it.
    private func wide(plan: BoothPlan, metrics: BoothMetrics, width: CGFloat, edges: Edges, fold: MapRect? = nil) -> some View {
        let inner = width - 2 * metrics.margin
        let gap = max(metrics.space(40), fold.map { CGFloat($0.width) + 24 } ?? 0)
        let split: CGFloat = metrics.size == .phoneLandscape ? 0.5 : 0.55
        let leading = fold.map {
            CGFloat(BoothFold.bookColumns(window: MapSize(width: Double(width), height: 0), fold: $0).leading)
                - metrics.margin - gap / 2
        } ?? (inner * split - gap / 2)
        return VStack(alignment: .leading, spacing: 0) {
            topBar(metrics)
            routeLine(metrics)
            HStack(alignment: .top, spacing: gap) {
                wideLeading(plan: plan, metrics: metrics)
                    // Into the leading margin, as one column does, so Now's ring isn't clipped.
                    .frame(width: max(0, leading) + metrics.margin)
                    .padding(.leading, -metrics.margin)
                ScrollView {
                    // The first label as far under the top as Now's, so the two column heads share a
                    // baseline (rule 3).
                    options(plan: plan, metrics: metrics, firstTop: metrics.space(8))
                        .padding(.bottom, metrics.space(36))
                }
                .scrollIndicators(.hidden)
                .overlay(alignment: .bottom) { fade(metrics.space(36)) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            HStack(spacing: gap) {
                HStack(spacing: 0) {
                    backButton(metrics)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    hop(plan: plan, metrics: metrics, span: hopSpan(metrics, wide: true))
                    // Back's width again, so the hop sits in the middle of its column.
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: 1)
                        .accessibilityHidden(true)
                }
                .frame(width: max(0, leading))
                requestButton(metrics)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .modifier(BoothFoot())
            .padding(.bottom, edges.bottom)
        }
        .padding(.horizontal, metrics.margin)
        .padding(.top, edges.top)
        .ignoresSafeArea(.container, edges: .bottom)
    }

    /// The two columns' leading one: Now and Up Next. A line shows whole or not at all (the reshoot gate's
    /// send-back 1): where the column is too short for all of Up Next (iPhone landscape with Now on two
    /// lines), Up Next leaves whole lines off its bottom, the note first, then the technique and flames, and
    /// a tap on it brings them back with the column scrolling. The title and the cues never go. The column
    /// ends `space(8)` above the bottom row, so the last line clears Mixed In's arc by more than 12pt. At
    /// accessibility sizes, and once Up Next is opened up, the column scrolls.
    @ViewBuilder
    private func wideLeading(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        if scrollsTogether || isNoteExpanded {
            ScrollView {
                widePlaying(plan: plan, metrics: metrics, dropping: 0)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        } else {
            ViewThatFits(in: .vertical) {
                widePlaying(plan: plan, metrics: metrics, dropping: 0)
                widePlaying(plan: plan, metrics: metrics, dropping: 1)
                widePlaying(plan: plan, metrics: metrics, dropping: 2)
                // Not even the title and the cues fit under Now: everything, scrolling.
                ScrollView {
                    widePlaying(plan: plan, metrics: metrics, dropping: 0)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func widePlaying(plan: BoothPlan, metrics: BoothMetrics, dropping: Int) -> some View {
        playing(plan: plan, metrics: metrics, gap: metrics.space(18), dropping: dropping)
            .padding(.top, metrics.space(8))
            .padding(.bottom, metrics.space(8))
            .padding(.leading, metrics.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Mixed In's arc, star to star: 112pt in one column and 130 in two on iPhone, at 1.25 on iPad and the
    /// Mac.
    private func hopSpan(_ metrics: BoothMetrics, wide: Bool) -> CGFloat {
        let base: CGFloat = wide ? 130 : 112
        return metrics.size == .large || metrics.size == .padPortrait ? base * 1.25 : base
    }

    /// The options fade into black over the bottom of their scroll view.
    private func fade(_ height: CGFloat) -> some View {
        LinearGradient(colors: [Color.boothBlack.opacity(0), Color.boothBlack], startPoint: .top, endPoint: .bottom)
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
                topBar(metrics)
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
                        VStack(alignment: .leading, spacing: 0) {
                            tabletopUpNext(plan: plan, metrics: metrics)
                            options(plan: plan, metrics: metrics, firstTop: booth.night?.upNext == nil ? 0 : metrics.space(14), oneLine: true)
                        }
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
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.85), value: booth.night?.nowID)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85), value: booth.night?.upNext)
    }

    /// The standing half's region: Now in the leading 52%, Up Next in the trailing 48%, their heads on one
    /// baseline, and at least 32pt from the end of Now's words to Up Next's star. It's as tall as a full Up
    /// Next at the current text size whether or not there is one (`BoothUpNextRoom`), so Now stays where it
    /// is as Up Next comes and goes. Nothing here is a button.
    private func standing(plan: BoothPlan, metrics: BoothMetrics, nowWidth: Double) -> some View {
        let upNextInset: CGFloat = 12
        // Up Next's star sits at 30% of its gutter: its leading edge, from the column's start.
        let starEdge = upNextInset + metrics.gutter * 0.3 - metrics.star(9) / 2
        return ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
            BoothUpNextRoom(metrics: metrics)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Group {
                    if let nowID = plan.nowID, let now = library.song(nowID) {
                        BoothNowBlock(song: now, metrics: metrics, upNextOut: plan.upNextLink?.cueOut)
                            .id(nowID)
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
                            metrics: metrics, isStanding: true, isNoteExpanded: .constant(false)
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
                            .transition(.opacity)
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

    /// Up Next at the head of the flat half's options, as a line of type led by its star: a tap shows its
    /// whole note under it.
    @ViewBuilder
    private func tabletopUpNext(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        if let next = booth.night?.upNext, let song = library.song(next.songID) {
            let link = plan.upNextLink
            let note = link?.notes.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // With no note there's nothing to open, so there's no row.
            if !note.isEmpty {
                Button {
                    withAnimation(Motion.standard.animation(reduceMotion: reduceMotion)) { isNoteExpanded.toggle() }
                } label: {
                    VStack(alignment: .leading, spacing: metrics.space(4)) {
                        BoothLabel(.boothLabelUpNext, metrics)
                            .padding(.leading, metrics.gutter)
                        BoothGutterRow(
                            star: BoothStar(
                                key: link?.nextKey ?? song.effectiveKey, diameter: metrics.star(7),
                                hollow: link == nil, stroke: metrics.hollowStroke
                            ),
                            gutter: metrics.gutter, lineSize: metrics.optionTitle
                        ) {
                            upNextTitleAndFacts(song: song, link: link, metrics: metrics)
                        }
                        // The note's start on one line, ending in an ellipsis; a tap opens all of it. 15pt at
                        // the default size, growing with the row's type.
                        Text(verbatim: "\u{201C}\(note)\u{201D}")
                            .font(.booth(metrics.length(15)))
                            .foregroundStyle(Color.boothInk2)
                            .multilineTextAlignment(.leading)
                            .lineLimit(isNoteExpanded ? nil : 1)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: isNoteExpanded)
                            .padding(.leading, metrics.gutter)
                    }
                    .frame(maxWidth: .infinity, minHeight: metrics.optionMinHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: tabletopUpNextSpoken(song: song, note: note)))
                .accessibilityIdentifier("booth.upNext.flat")
                .id(next.songID)
                .transition(upNextTransition)
            }
        }
    }

    /// The flat half's Up Next title, then its key and BPM; the BPM goes before the key when the column is
    /// narrow, and the title keeps a few letters (its ideal width, so a `ViewThatFits` around it measures
    /// that, not the whole title).
    private func upNextTitleAndFacts(song: Song, link: BoothPlan.Link?, metrics: BoothMetrics) -> some View {
        let least = dynamicTypeSize.isAccessibilitySize ? 0 : metrics.optionTitle * 3.5
        // At accessibility sizes the facts go under the title, as on the options.
        let row = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return row {
            Text(verbatim: song.display.title)
                .font(.booth(metrics.optionTitle, weight: .semibold))
                .foregroundStyle(Color.boothInk)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: least, idealWidth: least, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    upNextKey(song: song, link: link, metrics: metrics)
                    BoothBPM(bpm: song.effectiveBPM, size: metrics.facts)
                }
                upNextKey(song: song, link: link, metrics: metrics)
            }
        }
    }

    private func upNextKey(song: Song, link: BoothPlan.Link?, metrics: BoothMetrics) -> some View {
        BoothKeyCode(key: link?.nextKey ?? song.effectiveKey, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
    }

    private func tabletopUpNextSpoken(song: Song, note: String) -> String {
        var parts = [String(localized: .boothSpokenUpNext(song.display.title))]
        if !note.isEmpty { parts.append(String(localized: .boothSpokenNote(note))) }
        return parts.joined(separator: ", ")
    }

    /// The flat half's trailing 38%: Mixed In, the hop (the arc at the column's width less 24pt, the field
    /// 96pt tall), with Back and Request under it as words with their glyphs, all at the edge nearest the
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
            hop(plan: plan, metrics: metrics, span: max(80, CGFloat(width) - 24 - 16), fieldWidth: CGFloat(width) - 24)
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

    // MARK: - The top: End, the constellation, the clock

    private func topBar(_ metrics: BoothMetrics) -> some View {
        let night = BoothConstellation.make(night: booth.night, library: library)
        return HStack(spacing: 12) {
            Button {
                // With nothing played there's nothing to save: End just closes.
                if night.stars.isEmpty { endNight() } else { isEnding = true }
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
            Button {
                isNightListShown = true
            } label: {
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
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(night.stars.isEmpty)
            .accessibilityLabel(Text(.boothSpokenConstellation(String(localized: .boothEndSongs(night.stars.count)))))
            .accessibilityIdentifier("booth.constellation")
            clock(metrics)
        }
        .frame(minHeight: 44)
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

    /// Now, then Up Next `gap` under it (30pt on iPhone), with `dropping` of Up Next's lines left off.
    private func playing(plan: BoothPlan, metrics: BoothMetrics, gap: CGFloat, dropping: Int = 0) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let nowID = plan.nowID, let now = library.song(nowID) {
                BoothNowBlock(song: now, metrics: metrics, upNextOut: plan.upNextLink?.cueOut)
                    .id(nowID)
                    .transition(nowTransition)
            }
            upNext(plan: plan, metrics: metrics, dropping: dropping)
                .padding(.top, gap)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.85), value: booth.night?.nowID)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85), value: booth.night?.upNext)
    }

    /// Mixed In: the new Now slides up from Up Next's place while the old one fades out. Back runs it in
    /// reverse. Reduce Motion crossfades.
    private var nowTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return booth.lastMove == .forward
            ? .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity)
            : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .move(edge: .bottom).combined(with: .opacity))
    }

    /// A pick lifts into Up Next's slot from the options below; Mixed In carries it up into Now. Back brings
    /// it down from Now again.
    private var upNextTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return booth.lastMove == .forward
            ? .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity))
            : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .move(edge: .bottom).combined(with: .opacity))
    }

    /// Up Next, or with nothing picked one line, "Pick what's next" (28pt, `boothInk2`), and the options rise.
    @ViewBuilder
    private func upNext(plan: BoothPlan, metrics: BoothMetrics, dropping: Int = 0) -> some View {
        if let next = booth.night?.upNext, let song = library.song(next.songID), let nowID = plan.nowID {
            let link = plan.upNextLink
            BoothUpNextBlock(
                song: song, link: link,
                untried: link == nil ? booth.untriedCheck(from: nowID, to: song.id, plan: plan) : nil,
                isOnRoute: next.source == .route && booth.night?.request != nil,
                metrics: metrics, dropping: dropping, isNoteExpanded: $isNoteExpanded
            )
            .id(next.songID)
            .transition(upNextTransition)
        } else {
            Text(.boothPickNext)
                .font(.booth(metrics.cues))
                .foregroundStyle(Color.boothInk2)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                .padding(.leading, metrics.gutter)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("booth.pickNext")
                .transition(.opacity)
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

    /// Mixed In, the hop: Now's star to Up Next's on the gold arc, "Mixed In" under it, and the whole field
    /// the target (at least 136 by 84). Disabled with no Up Next: the trailing star a hollow ring, the arc
    /// and words at 40%.
    private func hop(plan: BoothPlan, metrics: BoothMetrics, span: CGFloat, fieldWidth: CGFloat? = nil) -> some View {
        let next = booth.night?.upNext.flatMap { library.song($0.songID) }
        let link = plan.upNextLink
        let nowKey = link?.nowKey ?? booth.nowPlayedKey ?? plan.nowID.flatMap { library.song($0) }?.effectiveKey
        return Button {
            mixIn()
        } label: {
            BoothHop(
                from: nowKey, to: link?.nextKey ?? next?.effectiveKey, hasUpNext: next != nil,
                untried: link == nil, span: span, fieldWidth: fieldWidth, metrics: metrics, drawn: hopDrawn
            )
        }
        .buttonStyle(BoothHopButtonStyle())
        // The bottom row's room goes to the hop first; Back and Request keep their least targets.
        .layoutPriority(1)
        .disabled(next == nil)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel(Text(.boothMixedIn))
        // First in the rotor: it's what you reach for mid-mix.
        .accessibilitySortPriority(10)
        .accessibilityIdentifier("booth.mixedIn")
    }

    /// Mixed In: the arc draws gold from Now's star to Up Next's (0.3s), then Up Next moves up into Now and
    /// the strip gains its star. Under Reduce Motion there's no drawing, and Now and Up Next crossfade.
    private func mixIn() {
        guard !isHopping, booth.night?.upNext != nil else { return }
        guard !reduceMotion else {
            booth.mixIn()
            announceNow()
            return
        }
        isHopping = true
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { hopDrawn = 0 }
        Task { @MainActor in
            // A frame with the arc gone, so the draw starts from Now's star.
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(.easeOut(duration: 0.3)) { hopDrawn = 1 }
            try? await Task.sleep(for: .milliseconds(300))
            booth.mixIn()
            announceNow()
            isHopping = false
        }
    }

    // MARK: - Options

    /// In the Set, Proven and Could Work: each label 14pt under the group before it (on iPhone), and the
    /// rows under it with no dividers.
    /// - Parameter firstTop: the space over the first label.
    /// - Parameter oneLine: each row one line (the tabletop's flat half).
    private func options(plan: BoothPlan, metrics: BoothMetrics, firstTop: CGFloat, oneLine: Bool = false) -> some View {
        let couldWork = Array(booth.couldWork(plan).prefix(BoothPlan.couldWorkLimit))
        let hasSetNext = plan.setNext.flatMap { library.song($0.songID) } != nil
        let between = metrics.space(14)
        return VStack(alignment: .leading, spacing: 0) {
            if let next = plan.setNext, let song = library.song(next.songID) {
                optionLabel(.boothLabelInTheSet, metrics, top: firstTop)
                BoothOptionRow(
                    song: song, link: next.link, prediction: nil, metrics: metrics, isKeyed: keyedOption == next.songID,
                    oneLine: oneLine
                ) {
                    booth.choose(next.songID, slotID: next.item.itemID, source: .set)
                }
                .accessibilityIdentifier("booth.option.set")
            }
            if !plan.proven.isEmpty {
                optionLabel(.boothLabelProven, metrics, top: hasSetNext ? between : firstTop)
                ForEach(plan.proven) { link in
                    if let song = library.song(link.songID) {
                        BoothOptionRow(
                            song: song, link: link, prediction: nil, metrics: metrics, isKeyed: keyedOption == link.songID,
                            oneLine: oneLine
                        ) {
                            booth.choose(link.songID, source: .proven)
                        }
                        .accessibilityIdentifier("booth.option.proven")
                    }
                }
            }
            if !couldWork.isEmpty {
                optionLabel(.boothLabelCouldWork, metrics, top: hasSetNext || !plan.proven.isEmpty ? between : firstTop)
                ForEach(couldWork) { prediction in
                    if let song = library.song(prediction.songID) {
                        BoothOptionRow(
                            song: song, link: nil, prediction: prediction, metrics: metrics,
                            isKeyed: keyedOption == prediction.songID, oneLine: oneLine
                        ) {
                            booth.choose(prediction.songID, source: .predicted)
                        }
                        .accessibilityIdentifier("booth.option.predicted")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.25), value: booth.night?.nowID)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85), value: booth.night?.upNext)
    }

    private func optionLabel(_ text: LocalizedStringResource, _ metrics: BoothMetrics, top: CGFloat) -> some View {
        BoothLabel(text, metrics)
            .padding(.leading, metrics.gutter)
            .padding(.top, top)
            .padding(.bottom, metrics.space(2))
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
            .font(.booth(metrics.barText, weight: .medium))
            .foregroundStyle(canGoBack ? Color.boothInk2 : Color.ink3)
            .frame(minWidth: metrics.barTarget.width, minHeight: metrics.barTarget.height, alignment: .leading)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: 0.3), value: booth.backPill)
        }
        .buttonStyle(.plain)
        .keyboardShortcut("z", modifiers: .command)
        .accessibilityLabel(to.map { Text(.boothBackTo($0.title)) } ?? Text(.boothBack))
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
            .font(.booth(metrics.barText, weight: .medium))
            .foregroundStyle(Color.boothInk)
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

/// Booth's bottom row, Back, Mixed In and Request: a container VoiceOver walks into, named so the UI tests
/// know it. Nothing behind it but the night.
private struct BoothFoot: ViewModifier {
    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("booth.foot")
    }
}
