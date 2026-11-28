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
/// or Up Next is cut.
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

    var body: some View {
        GeometryReader { proxy in
            let layout = Layout(size: proxy.size, regularWidth: isRegularWidth)
            let metrics = BoothMetrics(size: layout.metricsSize, scale: typeScale / 100, increasedContrast: contrast == .increased)
            let plan = booth.plan
            ZStack {
                Color.boothBlack.ignoresSafeArea()
                if booth.night?.played.isEmpty != false {
                    empty(metrics)
                } else if layout.isWide {
                    wide(plan: plan, metrics: metrics, width: proxy.size.width)
                } else {
                    narrow(plan: plan, metrics: metrics)
                }
            }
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

    private func wide(plan: BoothPlan, metrics: BoothMetrics, width: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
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
            .frame(width: width * 0.55)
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
            .frame(width: width * 0.45)
        }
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

    private func mixedIn(_ metrics: BoothMetrics) -> some View {
        Button {
            booth.mixIn()
            announceNow()
        } label: {
            Text(.boothMixedIn)
                .font(.booth(metrics.button, weight: .semibold))
                .foregroundStyle(Color.goldInk)
                .frame(maxWidth: .infinity, minHeight: metrics.mixedInHeight)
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
    private func options(plan: BoothPlan, metrics: BoothMetrics, firstTop: CGFloat = 12) -> some View {
        let couldWork = Array(booth.couldWork(plan).prefix(BoothPlan.couldWorkLimit))
        let hasSetNext = plan.setNext.flatMap { library.song($0.songID) } != nil
        return VStack(alignment: .leading, spacing: 10) {
            if let next = plan.setNext, let song = library.song(next.songID) {
                BoothLabel(.boothLabelInTheSet, metrics)
                    .padding(.top, firstTop)
                BoothOptionCard(
                    song: song, link: next.link, prediction: nil, metrics: metrics, isKeyed: keyedOption == next.songID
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
                            song: song, link: link, prediction: nil, metrics: metrics, isKeyed: keyedOption == link.songID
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
                            isKeyed: keyedOption == prediction.songID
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
    private func bar(_ metrics: BoothMetrics, glyphsOnly: Bool) -> some View {
        let canGoBack = booth.night?.canGoBack == true
        return HStack(spacing: 12) {
            Button {
                if canGoBack { booth.back() }
            } label: {
                Label { Text(.boothBack) } icon: { Image(systemName: "arrow.uturn.backward") }
                    .labelStyle(BarLabelStyle(glyphsOnly: glyphsOnly, trailingIcon: false))
                    .font(.booth(metrics.barText, weight: .semibold))
                    .foregroundStyle(canGoBack ? Color.boothInk : Color.ink3)
                    .padding(.horizontal, 16)
                    .frame(minWidth: metrics.barHeight, minHeight: metrics.barHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("z", modifiers: .command)
            .accessibilityHidden(!canGoBack)
            .accessibilityIdentifier("booth.back")
            Spacer(minLength: 0)
            Button {
                isRequesting = true
            } label: {
                Label { Text(.boothRequest) } icon: { Image(systemName: "magnifyingglass") }
                    .labelStyle(BarLabelStyle(glyphsOnly: glyphsOnly, trailingIcon: true))
                    .font(.booth(metrics.barText, weight: .semibold))
                    .foregroundStyle(Color.boothInk)
                    .padding(.horizontal, 22)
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
