import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Booth (docs/design/booth.md): the screen beside the controller on the night. Pure black, huge type, one
/// thumb. Now, Up Next (the song picked to mix into, with how), the gold Mixed In, and the options below:
/// In the Set, Proven, Could Work. Back and Request sit in the thumb's reach; End is top leading, and the
/// night so far draws a constellation across the top beside the clock.
///
/// iPhone portrait is one column with Now and Up Next pinned and the options scrolling under them; iPad and
/// iPhone landscape, and a Mac window wider than 900pt, are two columns (55% and 45%). iPad portrait is the
/// iPhone layout at 1.25 times. At accessibility text sizes everything scrolls together, so nothing in Now
/// or Up Next is cut. An iPhone Duo half open is the tabletop (Now and Up Next standing, the options and
/// Mixed In flat under the hands) or the book (the two columns split at the fold), behind
/// `BoothTabletop.isEnabled`.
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
            ZStack {
                Color.boothBlack.ignoresSafeArea()
                if booth.night?.played.isEmpty != false {
                    empty(metrics)
                } else if case .tabletop(let fold) = posture {
                    tabletop(
                        plan: plan,
                        metrics: BoothMetrics(size: .tabletop, scale: typeScale / 100, increasedContrast: contrast == .increased),
                        fold: fold, size: proxy.size
                    )
                    .transition(.opacity)
                } else if case .book(let fold) = posture {
                    wide(plan: plan, metrics: metrics, width: proxy.size.width, fold: fold)
                        .transition(.opacity)
                } else if layout.isWide {
                    wide(plan: plan, metrics: metrics, width: proxy.size.width)
                        .transition(.opacity)
                } else {
                    narrow(plan: plan, metrics: metrics)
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
            guard regularWidth else { return .phone }
            #if os(macOS)
            return .large
            #else
            return isWide ? .large : .padPortrait
            #endif
        }
    }

    /// At accessibility sizes Now and Up Next can't stay pinned: everything scrolls together.
    private var scrollsTogether: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    private func narrow(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        VStack(spacing: 0) {
            topBar(metrics)
            routeStrip(metrics)
            if scrollsTogether {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        playing(plan: plan, metrics: metrics)
                        options(plan: plan, metrics: metrics)
                    }
                    .padding(.horizontal, metrics.margin)
                    .padding(.vertical, 12)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { pinnedMixedIn(metrics) }
            } else {
                // Pinned at its full height: the options' scroll view takes what's left, and never squeezes
                // the note to one line.
                playing(plan: plan, metrics: metrics)
                    .padding(.horizontal, metrics.margin)
                    .padding(.vertical, 12)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    options(plan: plan, metrics: metrics)
                        .padding(.horizontal, metrics.margin)
                        .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .safeAreaInset(edge: .bottom, spacing: 0) { pinnedMixedIn(metrics) }
            }
            foot(metrics)
        }
    }

    /// Two columns, 55% and 45%; on a Duo half open as a book, split at the fold with nothing across it.
    private func wide(plan: BoothPlan, metrics: BoothMetrics, width: CGFloat, fold: MapRect? = nil) -> some View {
        let columns = fold.map { BoothFold.bookColumns(window: MapSize(width: width, height: 0), fold: $0) }
            ?? (leading: Double(width * 0.55), trailing: Double(width * 0.45))
        return HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                topBar(metrics, showsClock: false)
                routeStrip(metrics)
                ScrollView {
                    playing(plan: plan, metrics: metrics)
                        .padding(.horizontal, metrics.margin)
                        .padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .safeAreaInset(edge: .bottom, spacing: 0) { pinnedMixedIn(metrics) }
            }
            .frame(width: columns.leading)
            if let fold {
                Color.boothBlack
                    .frame(width: fold.width)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 0) {
                // The clock keeps the screen's top trailing corner, over the options.
                HStack {
                    Spacer(minLength: 0)
                    clock(metrics)
                }
                .padding(.horizontal, metrics.margin - 8)
                .frame(minHeight: 44)
                ScrollView {
                    options(plan: plan, metrics: metrics, firstTop: 0)
                        .padding(.horizontal, metrics.margin)
                        .padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
                foot(metrics)
            }
            .frame(width: columns.trailing)
        }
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
                // Fits whole, or shrinks its titles; at the largest text sizes it scrolls rather than cut.
                ViewThatFits(in: .vertical) {
                    standing(plan: plan, metrics: metrics, nowWidth: parts.now.width)
                    ScrollView {
                        standing(plan: plan, metrics: metrics, nowWidth: parts.now.width)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .frame(width: size.width, height: parts.standing.height, alignment: .top)
            .clipped()
            // The fold: nothing on it, nothing across it.
            Color.boothBlack
                .frame(height: fold.height)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    routeStrip(metrics)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            tabletopUpNext(plan: plan, metrics: metrics)
                            options(plan: plan, metrics: metrics, firstTop: booth.night?.upNext == nil ? 0 : 6, oneLine: true)
                        }
                        .padding(.leading, metrics.margin)
                        .padding(.trailing, 8)
                        .padding(.vertical, 10)
                    }
                    .scrollIndicators(.hidden)
                }
                .frame(width: parts.options.width)
                tabletopControls(metrics)
                    .frame(width: parts.controls.width)
            }
            .frame(width: size.width, height: parts.flat.height, alignment: .top)
            .clipped()
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.85), value: booth.night?.nowID)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85), value: booth.night?.upNext)
    }

    /// The standing half under the top bar: Now in the leading 52%, Up Next in the trailing 48%. Nothing
    /// here is a button.
    private func standing(plan: BoothPlan, metrics: BoothMetrics, nowWidth: Double) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Group {
                if let nowID = plan.nowID, let now = library.song(nowID) {
                    BoothNowBlock(song: now, metrics: metrics, upNextOut: plan.upNextLink?.cueOut)
                        .id(nowID)
                        .transition(nowTransition)
                }
            }
            .padding(.leading, metrics.margin)
            .padding(.trailing, 12)
            .frame(width: nowWidth, alignment: .topLeading)
            Group {
                if let next = booth.night?.upNext, let song = library.song(next.songID), let nowID = plan.nowID {
                    let link = plan.upNextLink
                    BoothUpNextCard(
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
                        .accessibilityIdentifier("booth.pickNext")
                        .transition(.opacity)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, metrics.margin)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.vertical, 10)
        .allowsHitTesting(false)
    }

    /// Up Next at the head of the flat half's options, on `surface2`: a tap shows its whole note under it.
    @ViewBuilder
    private func tabletopUpNext(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        if let next = booth.night?.upNext, let song = library.song(next.songID) {
            let link = plan.upNextLink
            let note = link?.notes.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            Button {
                guard !note.isEmpty else { return }
                withAnimation(Motion.standard.animation(reduceMotion: reduceMotion)) { isNoteExpanded.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    // One line while UP NEXT, a few letters of the title and the key fit; otherwise (a
                    // narrow column, the largest text sizes) UP NEXT above the title and its facts.
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 6) {
                            BoothLabel(.boothLabelUpNext, metrics, onCard: true)
                                .fixedSize()
                            upNextTitleAndFacts(song: song, link: link, metrics: metrics)
                        }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                BoothLabel(.boothLabelUpNext, metrics, onCard: true)
                                    .fixedSize()
                                upNextTitleAndFacts(song: song, link: link, metrics: metrics)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                BoothLabel(.boothLabelUpNext, metrics, onCard: true)
                                    .fixedSize()
                                upNextTitleAndFacts(song: song, link: link, metrics: metrics)
                            }
                        }
                    }
                    if isNoteExpanded, !note.isEmpty {
                        Text(verbatim: "\u{201C}\(note)\u{201D}")
                            .font(.booth(metrics.note))
                            .foregroundStyle(Color.boothInk2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: metrics.optionMinHeight, alignment: .leading)
                .background(Color.surface2, in: shape)
                .overlay { shape.strokeBorder(Color.surface3, lineWidth: metrics.border) }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: tabletopUpNextSpoken(song: song, note: note)))
            .accessibilityIdentifier("booth.upNext.flat")
            .id(next.songID)
            .transition(upNextTransition)
        }
    }

    /// The flat half's Up Next title, then its key and BPM; the BPM goes before the key when the column is
    /// narrow, and the title keeps a few letters (its ideal width, so a `ViewThatFits` around it measures
    /// that, not the whole title).
    private func upNextTitleAndFacts(song: Song, link: BoothPlan.Link?, metrics: BoothMetrics) -> some View {
        let least = dynamicTypeSize.isAccessibilitySize ? 0 : metrics.optionTitle * 3.5
        // At accessibility sizes the facts go under the title, as on the option cards.
        let row = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 10))
        return row {
            Text(verbatim: song.display.title)
                .font(.booth(metrics.optionTitle, weight: .semibold))
                .foregroundStyle(Color.boothInk)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .frame(minWidth: least, idealWidth: least, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    upNextBadge(song: song, link: link, metrics: metrics)
                    if let bpm = song.effectiveBPM {
                        Text(verbatim: BPMText.whole(bpm))
                            .font(.booth(metrics.facts, design: .monospaced))
                            .foregroundStyle(Color.boothInk2)
                            .fixedSize()
                    }
                }
                upNextBadge(song: song, link: link, metrics: metrics)
            }
        }
    }

    private func upNextBadge(song: Song, link: BoothPlan.Link?, metrics: BoothMetrics) -> some View {
        BoothKeyBadge(key: link?.nextKey ?? song.effectiveKey, size: metrics.facts, played: link?.nextKey != nil, songID: song.id)
    }

    private func tabletopUpNextSpoken(song: Song, note: String) -> String {
        var parts = [String(localized: .boothSpokenUpNext(song.display.title))]
        if !note.isEmpty { parts.append(String(localized: .boothSpokenNote(note))) }
        return parts.joined(separator: ", ")
    }

    /// The flat half's trailing 38%: Mixed In, gold, the column's width and 96pt tall, with Back and Request
    /// under it, all at the edge nearest the DJ, away from the hinge. Back's pill sits above them.
    private func tabletopControls(_ metrics: BoothMetrics) -> some View {
        // At the largest text sizes in a short half, Mixed In comes down to the bar's height, and past that
        // the column scrolls, so Request is never cut off.
        ViewThatFits(in: .vertical) {
            tabletopControlStack(metrics, mixedInHeight: nil)
            tabletopControlStack(metrics, mixedInHeight: metrics.barHeight)
            ScrollView {
                tabletopControlStack(metrics, mixedInHeight: metrics.barHeight)
            }
            .scrollIndicators(.hidden)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.25), value: booth.backPill)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("booth.foot")
    }

    private func tabletopControlStack(_ metrics: BoothMetrics, mixedInHeight: CGFloat?) -> some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            if let pill = booth.backPill, let song = library.song(pill.songID) {
                Button {
                    booth.back()
                } label: {
                    Label {
                        Text(.boothBackTo(song.display.title))
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .font(.booth(metrics.reason, weight: .semibold))
                    .foregroundStyle(Color.boothInk)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Color.surface3, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
                .accessibilityIdentifier("booth.backPill")
            }
            if booth.night?.upNext != nil {
                mixedIn(metrics, height: mixedInHeight)
                    .transition(upNextTransition)
            }
            ViewThatFits(in: .horizontal) {
                bar(metrics, glyphsOnly: false, tight: true)
                bar(metrics, glyphsOnly: true, tight: true)
                bar(metrics, glyphsOnly: true, tight: true, stacked: true)
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
    }

    // MARK: - The top: End, the constellation, the clock

    private func topBar(_ metrics: BoothMetrics, showsClock: Bool = true) -> some View {
        let night = BoothConstellation.make(night: booth.night, library: library)
        return HStack(spacing: 12) {
            Button {
                // With nothing played there's nothing to save: End just closes.
                if night.stars.isEmpty { endNight() } else { isEnding = true }
            } label: {
                Text(.boothEnd)
                    .font(.booth((17 * metrics.scale).rounded(), weight: .semibold))
                    .foregroundStyle(Color.boothInk2)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(".", modifiers: .command)
            .accessibilityIdentifier("booth.end")
            Button {
                isNightListShown = true
            } label: {
                ScrollView(.horizontal) {
                    BoothConstellation(stars: night.stars, lines: night.lines, reveal: reveal)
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
            if showsClock { clock(metrics) }
        }
        .padding(.horizontal, metrics.margin - 8)
        .frame(minHeight: 44)
    }

    /// The time, in place of the hidden status bar.
    private func clock(_ metrics: BoothMetrics) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(verbatim: BoothText.clock(context.date))
                .font(.booth((17 * metrics.scale).rounded(), weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Color.boothInk2)
                .fixedSize()
        }
    }

    /// "Route to Levels · 3 hops", with ✕, while a request is open.
    @ViewBuilder
    private func routeStrip(_ metrics: BoothMetrics) -> some View {
        if let request = booth.night?.request, let song = library.song(request.songID) {
            HStack(spacing: 10) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.booth(metrics.reason, weight: .semibold))
                    .foregroundStyle(Color.boothInk2)
                    .accessibilityHidden(true)
                Group {
                    if let hops = request.hops {
                        let count = hopsText(hops: hops, path: request.path ?? [])
                        // One line when it fits; on a narrow phone the count goes under the song, whole,
                        // rather than ending in an ellipsis.
                        ViewThatFits(in: .horizontal) {
                            Text(.boothRoute(song.display.title, count))
                                .fixedSize()
                            // Two lines that may each wrap, so nothing is ever cut (a long title, AX sizes).
                            VStack(alignment: .leading, spacing: 0) {
                                Text(.boothRouteFinding(song.display.title))
                                Text(verbatim: count)
                                    .font(.booth(metrics.reason, weight: .medium))
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text(.boothRouteFinding(song.display.title))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.booth(metrics.reason, weight: .semibold))
                .foregroundStyle(Color.boothInk2)
                .padding(.vertical, 6)
                Spacer(minLength: 8)
                Button {
                    booth.dropRequest()
                } label: {
                    Image(systemName: "xmark")
                        .font(.booth(metrics.reason, weight: .semibold))
                        .foregroundStyle(Color.boothInk2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(.boothRouteClear))
                .help(Text(.boothRouteClear))
                .accessibilityIdentifier("booth.route.clear")
            }
            .padding(.leading, 14)
            .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, metrics.margin)
            .padding(.bottom, 4)
            .transition(.opacity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("booth.route")
        }
    }

    /// "3 hops", or "3 hops, 1 untried".
    private func hopsText(hops: Int, path: [String]) -> String {
        let count = String(localized: .boothRouteHops(hops))
        let untried = zip(path, path.dropFirst()).filter { library.graph.bestEdge(from: $0, to: $1) == nil }.count
        return untried > 0 ? String(localized: .boothRouteHopsUntried(count, untried)) : count
    }

    // MARK: - Now, Up Next, Mixed In

    private func playing(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let nowID = plan.nowID, let now = library.song(nowID) {
                BoothNowBlock(song: now, metrics: metrics, upNextOut: plan.upNextLink?.cueOut)
                    .id(nowID)
                    .transition(nowTransition)
            }
            upNext(plan: plan, metrics: metrics)
        }
        .overlayPreferenceValue(BoothHopAnchors.self) { anchors in
            hopLine(plan: plan, anchors: anchors)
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

    /// The hop line from just under Now's key badge, centred on it, to Up Next's card edge (desk
    /// 2026-11-17-booth, 35). Only while both are there and the run is long enough to read as a line.
    @ViewBuilder
    private func hopLine(plan: BoothPlan, anchors: BoothHopAnchors.Value) -> some View {
        if let badge = anchors.badge, let card = anchors.card, let nowID = plan.nowID,
           let next = booth.night?.upNext, let song = library.song(next.songID) {
            GeometryReader { proxy in
                let from = proxy[badge]
                let to = proxy[card]
                let top = from.maxY + 3
                if to.minY - top > 8 {
                    let link = plan.upNextLink
                    BoothHopLine(
                        from: link?.nowKey ?? booth.nowPlayedKey ?? library.song(nowID)?.effectiveKey,
                        to: link?.nextKey ?? song.effectiveKey,
                        untried: link == nil
                    )
                    .frame(height: to.minY - top)
                    .position(x: from.midX, y: (top + to.minY) / 2)
                }
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func upNext(plan: BoothPlan, metrics: BoothMetrics) -> some View {
        if let next = booth.night?.upNext, let song = library.song(next.songID), let nowID = plan.nowID {
            let link = plan.upNextLink
            // The hop line's room: `hopLine` draws it over this gap, from Now's badge to the card.
            Color.clear
                .frame(height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                BoothUpNextCard(
                    song: song, link: link,
                    untried: link == nil ? booth.untriedCheck(from: nowID, to: song.id, plan: plan) : nil,
                    isOnRoute: next.source == .route && booth.night?.request != nil,
                    metrics: metrics, isNoteExpanded: $isNoteExpanded
                )
            }
            .anchorPreference(key: BoothHopAnchors.self, value: .bounds) { BoothHopAnchors.Value(card: $0) }
            .id(next.songID)
            .transition(upNextTransition)
        } else {
            HStack(spacing: 8) {
                BoothLabel(.boothLabelUpNext, metrics)
                Text(.boothPickNext)
                    .font(.booth(metrics.note))
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .padding(.top, 16)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("booth.pickNext")
            .transition(.opacity)
        }
    }

    /// Mixed In, pinned above the bottom bar whenever there's an Up Next, at every text size: at the
    /// largest ones Now wraps and the cues stack, and Mixed In had scrolled below the fold (desk
    /// 2026-11-17-booth, the blocker). On black, so options scrolling under it don't show through.
    @ViewBuilder
    private func pinnedMixedIn(_ metrics: BoothMetrics) -> some View {
        if booth.night?.upNext != nil {
            mixedIn(metrics)
                .padding(.horizontal, metrics.margin)
                .padding(.vertical, 10)
                .background(Color.boothBlack)
                .transition(upNextTransition)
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

    /// - Parameter height: its least height, when not `metrics.mixedInHeight`.
    private func mixedIn(_ metrics: BoothMetrics, height: CGFloat? = nil) -> some View {
        Button {
            booth.mixIn()
            announceNow()
        } label: {
            Text(.boothMixedIn)
                .font(.booth(metrics.button, weight: .semibold))
                .foregroundStyle(Color.goldInk)
                .frame(maxWidth: .infinity, minHeight: height ?? metrics.mixedInHeight)
                .background(Color.starGold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .keyboardShortcut(.return, modifiers: .command)
        // First in the rotor: it's what you reach for mid-mix.
        .accessibilitySortPriority(10)
        .accessibilityIdentifier("booth.mixedIn")
    }

    // MARK: - Options

    /// - Parameter firstTop: the space over the first label. Two columns pass 0, so it lines up with Now's
    ///   label across the screen.
    ///   `oneLine` makes each card one line, 60pt (the tabletop's flat half).
    private func options(plan: BoothPlan, metrics: BoothMetrics, firstTop: CGFloat = 12, oneLine: Bool = false) -> some View {
        let couldWork = Array(booth.couldWork(plan).prefix(BoothPlan.couldWorkLimit))
        let hasSetNext = plan.setNext.flatMap { library.song($0.songID) } != nil
        return VStack(alignment: .leading, spacing: 10) {
            if let next = plan.setNext, let song = library.song(next.songID) {
                BoothLabel(.boothLabelInTheSet, metrics)
                    .padding(.top, firstTop)
                BoothOptionCard(
                    song: song, link: next.link, prediction: nil, metrics: metrics, isKeyed: keyedOption == next.songID,
                    oneLine: oneLine
                ) {
                    booth.choose(next.songID, slotID: next.item.itemID, source: .set)
                }
                .accessibilityIdentifier("booth.option.set")
            }
            if !plan.proven.isEmpty {
                BoothLabel(.boothLabelProven, metrics)
                    .padding(.top, hasSetNext ? 12 : firstTop)
                ForEach(plan.proven) { link in
                    if let song = library.song(link.songID) {
                        BoothOptionCard(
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
                BoothLabel(.boothLabelCouldWork, metrics)
                    .padding(.top, hasSetNext || !plan.proven.isEmpty ? 12 : firstTop)
                ForEach(couldWork) { prediction in
                    if let song = library.song(prediction.songID) {
                        BoothOptionCard(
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
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.25), value: booth.night?.nowID)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85), value: booth.night?.upNext)
    }

    // MARK: - The foot: Back's pill, Back and Request

    private func foot(_ metrics: BoothMetrics) -> some View {
        VStack(spacing: 8) {
            if let pill = booth.backPill, let song = library.song(pill.songID) {
                Button {
                    booth.back()
                } label: {
                    Label {
                        Text(.boothBackTo(song.display.title))
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .font(.booth(metrics.reason, weight: .semibold))
                    .foregroundStyle(Color.boothInk)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Color.surface3, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .accessibilityIdentifier("booth.backPill")
            }
            // Words and glyphs on one line; where the words don't fit beside each other (the largest text
            // sizes), the glyphs alone, named for VoiceOver.
            ViewThatFits(in: .horizontal) {
                bar(metrics, glyphsOnly: false)
                bar(metrics, glyphsOnly: true)
            }
        }
        .padding(.horizontal, metrics.margin)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.25), value: booth.backPill)
        .background(Color.boothBlack)
        // A container VoiceOver walks into, named so the UI tests know Booth's own bottom bar.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("booth.foot")
    }

    /// Back leading, Request trailing and filled. Back with nothing to take back stays where it is in `ink3`
    /// (4.6:1, where the system's disabled dimming measured 1.9:1) and does nothing.
    /// - Parameter tight: less room round the words, for the tabletop's narrower column.
    /// - Parameter stacked: Request under Back, when the two can't sit side by side.
    private func bar(_ metrics: BoothMetrics, glyphsOnly: Bool, tight: Bool = false, stacked: Bool = false) -> some View {
        let canGoBack = booth.night?.canGoBack == true
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: tight ? 6 : 12))
        return layout {
            Button {
                if canGoBack { booth.back() }
            } label: {
                Label { Text(.boothBack) } icon: { Image(systemName: "arrow.uturn.backward") }
                    .labelStyle(BarLabelStyle(glyphsOnly: glyphsOnly, trailingIcon: false))
                    .font(.booth(metrics.barText, weight: .semibold))
                    .foregroundStyle(canGoBack ? Color.boothInk : Color.ink3)
                    .padding(.horizontal, tight ? 8 : 16)
                    .frame(minWidth: metrics.barHeight, minHeight: metrics.barHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("z", modifiers: .command)
            .accessibilityHidden(!canGoBack)
            .accessibilityIdentifier("booth.back")
            if !stacked {
                Spacer(minLength: 0)
            }
            Button {
                isRequesting = true
            } label: {
                Label { Text(.boothRequest) } icon: { Image(systemName: "magnifyingglass") }
                    .labelStyle(BarLabelStyle(glyphsOnly: glyphsOnly, trailingIcon: true))
                    .font(.booth(metrics.barText, weight: .semibold))
                    .foregroundStyle(Color.boothInk)
                    .padding(.horizontal, tight ? 14 : 22)
                    .frame(minWidth: metrics.barHeight, minHeight: metrics.barHeight)
                    .background(Color.surface3, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("f", modifiers: .command)
            .accessibilityIdentifier("booth.request")
        }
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
            .padding(.horizontal, metrics.margin)
        }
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

/// The bottom bar's labels: "↶ Back" and "Request ⌕" on one line each, or the glyphs alone. The words stay
/// the label VoiceOver reads either way.
private struct BarLabelStyle: LabelStyle {
    let glyphsOnly: Bool
    let trailingIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        if glyphsOnly {
            Label(configuration)
                .labelStyle(.iconOnly)
        } else {
            HStack(spacing: 8) {
                if !trailingIcon { configuration.icon }
                configuration.title
                    .lineLimit(1)
                    .fixedSize()
                if trailingIcon { configuration.icon }
            }
        }
    }
}
