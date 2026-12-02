import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Find a Path (Nick, 2026-11-17): pick any two songs and Starhop suggests a way to hop between them through
/// the library, a little different each time you ask. "Songs between" sets how long the walk is (Any picks
/// the shortest good one); Another Path asks again with a new seed. A path can be kept as a chain, and each
/// new link jotted as an idea, so the suggestion becomes something to try.
///
/// The engine is `RouteFinder` (StarhopCore/Routes): key, tempo and energy, with a strong pull towards
/// transitions already saved.
///
/// The look (docs/design/path-and-add.md, 2026-11-28; art-bar rule 16): the sheet is the path. From is its
/// first star and To its last, with the suggestion's songs between, so there are no From and To boxes: one
/// line of stars in a 26pt gutter, each in its key colour, joined by the hop line from key colour into key
/// colour, solid where the link is proven and dashed where it's new or only an idea. Each song is type
/// beside its star, and between two stars the hop in words. No card, no chip, no filled button: Save as
/// Chain is gold words at the foot, Show in Star Map the toolbar's hop glyph, Jot a word on each new link.
struct RouteSheet: View {
    let request: AppModel.RouteRequest

    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppModel.self) private var app
    @Environment(\.proGate) private var proGate
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    /// The sample sky: no share card (a sample is never sent anywhere as someone's own).
    @Environment(\.isSampleSky) private var isSampleSky

    @State private var fromID: String?
    @State private var toID: String?
    @State private var between: Int = 0
    @State private var seed: UInt64 = 1
    @State private var picking: End?
    @State private var didStart = false
    /// The paths already shown for these ends: Another Path skips them while there's anything else.
    @State private var seen: [[String]] = []
    /// The path on show. It's found again when the ends, Songs Between or the seed change, not when the
    /// library's transitions do, so jotting a link leaves the path (and its words) where they are.
    @State private var shown: ShownPath?
    @State private var preparedShareCard: PreparedShareCard?
    /// The links jotted from this sheet: their Jot reads "Jotted".
    @State private var jotted: Set<RoutePair> = []
    /// A search is under way: the gap says nothing yet.
    @State private var finding = false
    #if os(iOS)
    /// What the iPad's sheet is fitted to: the bar above, the path that scrolls, the foot below.
    @State private var fit = SheetFit()
    #endif

    @ScaledMetric(relativeTo: .body) private var titleSize = RouteType.Base.title
    @ScaledMetric(relativeTo: .subheadline) private var artistSize = RouteType.Base.artists
    @ScaledMetric(relativeTo: .subheadline) private var factSize = RouteType.Base.facts
    @ScaledMetric(relativeTo: .footnote) private var hopSize = RouteType.Base.hop
    @ScaledMetric(relativeTo: .caption2) private var endSize = RouteType.Base.end
    @ScaledMetric(relativeTo: .footnote) private var labelSize = RouteType.Base.label
    @ScaledMetric(relativeTo: .subheadline) private var wordSize = RouteType.Base.word
    @ScaledMetric(relativeTo: .body) private var footSize = RouteType.Base.foot
    @ScaledMetric(relativeTo: .footnote) private var summarySize = RouteType.Base.summary
    @ScaledMetric(relativeTo: .subheadline) private var noteSize = RouteType.Base.note
    @ScaledMetric(relativeTo: .subheadline) private var bpmColumn = RouteType.Base.bpmColumn

    enum End: String, Identifiable {
        case from
        case to

        var id: String { rawValue }
    }

    /// The type at this text size.
    private var type: RouteType {
        RouteType(
            title: titleSize, artists: artistSize, facts: factSize, hop: hopSize, end: endSize, label: labelSize,
            word: wordSize, foot: footSize, summary: summarySize, note: noteSize, bpmColumn: bpmColumn,
            wraps: dynamicTypeSize.isAccessibilitySize
        )
    }

    /// What the path is found from: a change to any of these asks again.
    private var query: RouteQuery {
        RouteQuery(fromID: fromID, toID: toID, between: between, seed: seed, songs: library.songs.count)
    }

    var body: some View {
        let share = shareRequest
        Group {
            #if os(iOS)
            NavigationStack {
                content
                    .navigationTitle(Text(.routeTitle))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { dismiss() }
                        }
                        ToolbarItemGroup(placement: .primaryAction) {
                            if !isSampleSky { sharePath(share) }
                            showInStarMap
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: {
                        fit.bars = $0
                    }
            }
            // On iPad a centred sheet as tall as its path: 540 wide, and the bar, the path and the foot high,
            // so To shows without a scroll up to three between (a 3-between path is about 730), and to four
            // where the window has the room. The system keeps it inside the window's margins; past that the
            // path scrolls, as on the phone. The phone's sheet is the large detent, the default. The ideal
            // frame carries the same size: its change is what has the system ask the sizing again as the path
            // arrives (without it the sheet kept the first height, before there was a path).
            .frame(idealWidth: 540, idealHeight: fit.height)
            .presentationSizing(MeasuredSheetSizing(width: 540, height: fit.height))
            #else
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text(.routeTitle)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if !isSampleSky {
                        sharePath(share)
                            .buttonStyle(.glass)
                    }
                    // The system's glass button (2026-11-29; a bare glyph until then).
                    showInStarMap
                        .buttonStyle(.glass)
                }
                .padding(.horizontal, RouteLayout.margin)
                .padding(.top, 14)
                .padding(.bottom, 4)
                content
            }
            // 640 tall, as the Mac's other sheets: 760 ran past the foot of a 1280×800 window, cutting Close
            // (Nick pass, 504 dry run). The path scrolls above the foot, which stays.
            .frame(width: 540, height: 640)
            #endif
        }
        .background(Color.nightNavy)
        .onAppear(perform: start)
        .task(id: query) { await findPath(query) }
        .prepareShareCard(share, in: library, result: $preparedShareCard)
        .sheet(item: $picking) { end in
            GoToSongView(style: .sheet) { id in
                if end == .from { fromID = id } else { toID = id }
                seed = 1
                seen = []
            }
            #if os(macOS)
            .frame(width: 420, height: 520)
            #endif
        }
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        fromID = request.fromID
        toID = request.toID
        #if DEBUG
        // `-StarhopRouteBetween <0-4>`: opens with that many songs between, for the shots.
        if let value = DebugFlags.string("StarhopRouteBetween").flatMap(Int.init), (0...4).contains(value) {
            between = value
        }
        // `-StarhopRouteNoPicker YES`: an end left empty stays empty, without Go to Song over it.
        if DebugFlags.bool("StarhopRouteNoPicker") { return }
        #endif
        if fromID == nil { picking = .from } else if toID == nil { picking = .to }
    }

    /// The first route the finder returns for what's chosen that hasn't been shown yet, with the mix check's
    /// word for each link that isn't saved. The search runs off the main thread, and a burst of changes (the
    /// songs arriving at launch) asks once; until it answers, the path on show stays.
    private func findPath(_ query: RouteQuery) async {
        guard let fromID = query.fromID, let toID = query.toID, fromID != toID else {
            shown = nil
            finding = false
            return
        }
        finding = true
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return }
        let songs = library.songs
        let transitions = library.transitions
        let seen = seen
        let hops: ClosedRange<Int>? = query.between == 0 ? nil : (query.between + 1)...(query.between + 1)
        let seed = query.seed
        let route = await Task.detached(priority: .userInitiated) {
            let found = RouteFinder.routes(
                from: fromID, to: toID, songs: songs, transitions: transitions, hops: hops, seed: seed, count: 6
            )
            return found.first { !seen.contains($0.songIDs) } ?? found.first
        }.value
        guard !Task.isCancelled else { return }
        var checks: [Int: MixCheckResult] = [:]
        if let route {
            let context = library.mixContext
            for (index, hop) in route.hops.enumerated() where hop.savedStatus == nil {
                if let from = library.song(hop.from), let to = library.song(hop.to) {
                    checks[index] = MixCheck.check(from: from, to: to, context: context)
                }
            }
        }
        withAnimation(Motion.standard.current) {
            shown = route.map { ShownPath(route: $0, checks: checks) }
        }
        finding = false
    }

    // MARK: - Content

    private var content: some View {
        let type = type
        let pinned = !type.wraps ? shown : nil
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    RouteBetweenLine(between: $between, type: type, canAskAgain: shown != nil, another: anotherPath)
                        .padding(.bottom, type.wraps ? 16 : 10)
                    path(type)
                    if type.wraps, let shown {
                        // At accessibility sizes the foot scrolls with the path: pinned, it took half the screen.
                        foot(shown.route, type: type)
                            .padding(.top, 16)
                    }
                }
                .padding(.horizontal, RouteLayout.margin)
                .padding(.top, 4)
                .padding(.bottom, pinned == nil ? 16 : 28)
                #if os(iOS)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit.path = $0 }
                #endif
            }
            .scrollBounceBehavior(.basedOnSize)
            // The path fades into the night over 24pt above the foot, rather than meeting a hard edge (the
            // system's edge effect stays off: it's this fade's job).
            .scrollEdgeEffectHidden(true, for: .bottom)
            .overlay(alignment: .bottom) {
                if pinned != nil {
                    LinearGradient(colors: [Color.nightNavy.opacity(0), Color.nightNavy], startPoint: .top, endPoint: .bottom)
                        .frame(height: 24)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
            // The foot stays in reach under the path as it scrolls: on iPad the form sheet put Save as Chain
            // below the fold (audit 2026-11-18 night).
            if let pinned {
                foot(pinned.route, type: type)
                    .padding(.horizontal, RouteLayout.margin)
                    #if os(iOS)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit.foot = $0 }
                    .onDisappear { fit.foot = 0 }
                    #endif
                    .transition(.opacity)
            }
        }
    }

    /// The path, star by star: the suggestion when there is one, otherwise the two ends with what's missing
    /// between them.
    @ViewBuilder
    private func path(_ type: RouteType) -> some View {
        Group {
            if let shown {
                let route = shown.route
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(route.songIDs.enumerated()), id: \.offset) { index, id in
                        if let song = library.song(id) {
                            let role: RouteSongLine.Role = index == 0 ? .from : index == route.songIDs.count - 1 ? .to : .middle
                            RouteSongLine(song: song, role: role, index: index, type: type) {
                                picking = role == .from ? .from : .to
                            }
                        }
                        if index < route.hops.count {
                            hopLine(index, in: shown, type: type)
                        }
                    }
                }
                .backgroundPreferenceValue(StarCenters.self) { centers in
                    GutterLines(segments: segments(route), centers: centers)
                }
                .id(route.id)
                .transition(.opacity)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    end(.from, index: 0, type: type)
                    RouteGapLine(note: gapNote, type: type)
                    end(.to, index: 1, type: type)
                }
                .backgroundPreferenceValue(StarCenters.self) { centers in
                    GutterLines(segments: [emptySegment], centers: centers)
                }
            }
        }
        .animation(Motion.standard, value: shown?.route.id)
    }

    /// What the gap between two ends with no path says: nothing while an end is missing.
    private var gapNote: LocalizedStringResource? {
        guard let fromID, let toID, !finding else { return nil }
        return fromID == toID ? .routeSameSong : .routeNone
    }

    /// An end with no path yet: its song, or a hollow ring and "Pick a song".
    @ViewBuilder
    private func end(_ end: End, index: Int, type: RouteType) -> some View {
        if let song = (end == .from ? fromID : toID).flatMap({ library.song($0) }) {
            RouteSongLine(song: song, role: end == .from ? .from : .to, index: index, type: type) {
                picking = end
            }
        } else {
            RouteEmptyEnd(end: end, index: index, type: type) { picking = end }
        }
    }

    private func hopLine(_ index: Int, in shown: ShownPath, type: RouteType) -> some View {
        let hop = shown.route.hops[index]
        let pair = RoutePair(from: hop.from, to: hop.to)
        return RouteHopLine(
            index: index, state: hopState(hop, check: shown.checks[index]),
            from: library.song(hop.from), to: library.song(hop.to), type: type,
            isJotted: jotted.contains(pair)
        ) {
            jot(pair)
        }
    }

    private func hopState(_ hop: Route.Hop, check: MixCheckResult?) -> RouteHopLine.Link {
        guard let saved = hop.savedStatus else { return .new(check) }
        let transition = library.graph.outgoing[hop.from]?.first(where: { $0.to == hop.to })?.transition
        return saved.status == .idea
            ? .idea(rating: saved.rating, transition: transition)
            : .proven(rating: saved.rating, transition: transition)
    }

    // MARK: - The gutter's line

    /// One piece of line per hop, from key colour into key colour: solid for a proven link, dashed for a
    /// new one or an idea (an idea isn't proven).
    private func segments(_ route: Route) -> [GutterSegment] {
        route.hops.enumerated().map { index, hop in
            let status = hop.savedStatus?.status
            return GutterSegment(
                from: index, to: index + 1,
                fromColor: starColor(hop.from), toColor: starColor(hop.to),
                dashed: status == nil || status == .idea,
                gapFrom: index == 0 ? RouteStar.Style.end.clearance : RouteStar.Style.middle.clearance,
                gapTo: index + 1 == route.hops.count ? RouteStar.Style.end.clearance : RouteStar.Style.middle.clearance
            )
        }
    }

    /// From and To with no path between: a dashed `ink3` line.
    private var emptySegment: GutterSegment {
        GutterSegment(
            from: 0, to: 1, fromColor: .ink3, toColor: .ink3, dashed: true,
            gapFrom: (fromID == nil ? RouteStar.Style.empty : .end).clearance,
            gapTo: (toID == nil ? RouteStar.Style.empty : .end).clearance
        )
    }

    private func starColor(_ id: String) -> Color {
        library.song(id)?.effectiveKey.map { KeyPalette.color($0, scheme: .dark) } ?? .ink3
    }

    // MARK: - Actions

    private func anotherPath() {
        if let shown { seen.append(shown.route.songIDs) }
        seed &+= 1
        Haptics.selection()
    }

    private var shareRequest: ShareCardRequest? {
        guard !isSampleSky, let ids = shown?.route.songIDs, let card = ShareCard(path: ids.compactMap({ library.song($0) })) else { return nil }
        return ShareCardRequest(card: card, libraryRevision: library.revision, locale: locale)
    }

    private func sharePath(_ request: ShareCardRequest?) -> some View {
        CardShareButton(file: preparedShareCard?.matching(request), identifier: "route.share")
    }

    /// The toolbar's hop glyph: draws the path on the sky (the app says "Star Map" everywhere, usability-2, 7).
    private var showInStarMap: some View {
        Button {
            guard let route = shown?.route else { return }
            // To the sky, not the tree: the path draws on there, across the stars.
            app.mapPath.removeAll()
            app.section = .map
            app.skyRoute = route.songIDs
            dismiss()
        } label: {
            Label { Text(.commandShowOnMap) } icon: {
                Image.symbol(Image.hopSymbolName)
                    .foregroundStyle(shown == nil ? Color.ink3 : Color.goldText)
            }
            .labelStyle(.iconOnly)
            #if os(macOS)
            .font(.system(size: 17, weight: .semibold))
            #endif
        }
        .disabled(shown == nil)
        .help(Text(.commandShowOnMap))
        .accessibilityIdentifier("route.showInSky")
    }

    /// Save as Chain, in gold words with the chain's glyph, and what it saves under it: "5 songs, Paper
    /// Lanterns to Last Tram Home". On the Mac, Close leads the row and Save as Chain trails it.
    @ViewBuilder
    private func foot(_ route: Route, type: RouteType) -> some View {
        let first = library.song(route.songIDs.first ?? "")?.display.title ?? ""
        let last = library.song(route.songIDs.last ?? "")?.display.title ?? ""
        let summary = Text(.routeChainSummary(songs: route.songIDs.count, first, last))
        #if os(macOS)
        // Close the system's glass button and Save as Chain the gold prominent glass, goldInk words
        // (2026-11-29; words on the night until then): the native macOS 26 controls, not the filled pills
        // art-bar.md 16 means.
        HStack(alignment: .center, spacing: 16) {
            Button(role: .close) { dismiss() }
                .buttonStyle(.glass)
                .controlSize(.large)
                .font(.system(size: type.foot))
                .foregroundStyle(.ink1)
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 8)
            summary
                .font(.system(size: type.summary))
                .foregroundStyle(.ink2)
                .lineLimit(1)
                .truncationMode(.middle)
            Button { saveChain(route) } label: {
                saveChainLabel(type, ink: .goldInk)
            }
            .buttonStyle(.glassProminent)
            .tint(.starGold)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("route.saveChain")
        }
        .frame(minHeight: 56)
        #else
        Button { saveChain(route) } label: {
            VStack(spacing: 3) {
                saveChainLabel(type)
                summary
                    .font(.system(size: type.summary))
                    .foregroundStyle(.ink2)
                    .multilineTextAlignment(.center)
                    .lineLimit(type.wraps ? nil : 1)
                    .truncationMode(.middle)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        // Voice Control: its title, not the title and the line under it.
        .accessibilityInputLabels([Text(.routeSaveChain)])
        .accessibilityIdentifier("route.saveChain")
        #endif
    }

    /// `ink`: gold words on the night (iOS), goldInk on the Mac's gold glass.
    private func saveChainLabel(_ type: RouteType, ink: Color = .goldText) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
            Text(.routeSaveChain)
        }
        .font(.system(size: type.foot, weight: .semibold))
        .foregroundStyle(ink)
    }

    // MARK: - Saving

    /// Jot: one new link goes in as an idea, its own undo step (`addTransition` registers one). The line
    /// stays dashed, since an idea isn't proven, and the word becomes "Jotted".
    private func jot(_ pair: RoutePair) {
        // A new transition for the free plan's 20.
        guard !jotted.contains(pair), proGate(.newTransitions(1)) else { return }
        guard actions.addTransition(from: pair.from, to: pair.to) != nil else { return }
        withAnimation(Motion.standard.current) { _ = jotted.insert(pair) }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    /// Save as Chain: a chain of the path's songs, named for its ends, opened.
    private func saveChain(_ route: Route) {
        // A new chain, so the free plan's one set or chain may be taken.
        guard proGate(.newSet), let chain = actions.newSet(kind: .chain, songIDs: route.songIDs) else { return }
        let first = library.song(route.songIDs.first ?? "")?.display.title ?? ""
        let last = library.song(route.songIDs.last ?? "")?.display.title ?? ""
        actions.renameSet(chain.id, to: String(localized: .routeChainName(first, last)))
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            app.showSet(chain.id)
        }
    }
}

// MARK: - Values

/// What the path is found from.
private struct RouteQuery: Equatable {
    var fromID: String?
    var toID: String?
    var between: Int
    var seed: UInt64
    /// The library's size, so a path is found once the songs are in (a launch that imports first).
    var songs: Int
}

/// The path on show, and the mix check for each link that isn't saved, by hop.
#if os(iOS)
/// The heights the iPad's sheet is fitted to, as they're measured.
private struct SheetFit: Equatable {
    var bars: CGFloat = 0
    var path: CGFloat = 0
    var foot: CGFloat = 0

    /// Before the path is measured, a 3-between path's height.
    var height: CGFloat {
        path == 0 ? 720 : (bars + path + foot).rounded(.up)
    }
}
#endif

private struct ShownPath {
    let route: Route
    let checks: [Int: MixCheckResult]
}

/// One link, from song to song.
private struct RoutePair: Hashable {
    let from: String
    let to: String
}

extension Route.Hop {
    /// The saved transition's status and rating, when this hop is one.
    fileprivate var savedStatus: (status: TransitionStatus, rating: Int)? {
        for reason in reasons {
            if case let .savedTransition(_, rating, status, _) = reason { return (status, rating) }
        }
        return nil
    }
}

/// The sheet's type, scaled with Dynamic Type on iPhone and iPad (the Mac's at its own sizes).
private struct RouteType {
    enum Base {
        #if os(macOS)
        static let title: CGFloat = 14
        static let artists: CGFloat = 12
        static let facts: CGFloat = 12
        static let hop: CGFloat = 12
        static let end: CGFloat = 10
        static let label: CGFloat = 12
        static let word: CGFloat = 13
        static let foot: CGFloat = 14
        static let summary: CGFloat = 12
        static let note: CGFloat = 13
        static let bpmColumn: CGFloat = 28
        #else
        static let title: CGFloat = 17
        static let artists: CGFloat = 14
        static let facts: CGFloat = 15
        static let hop: CGFloat = 13
        static let end: CGFloat = 11
        static let label: CGFloat = 13
        static let word: CGFloat = 15
        static let foot: CGFloat = 17
        static let summary: CGFloat = 13
        static let note: CGFloat = 14
        static let bpmColumn: CGFloat = 34
        #endif
    }

    let title: CGFloat
    let artists: CGFloat
    let facts: CGFloat
    let hop: CGFloat
    let end: CGFloat
    let label: CGFloat
    let word: CGFloat
    let foot: CGFloat
    let summary: CGFloat
    let note: CGFloat
    let bpmColumn: CGFloat
    /// Accessibility sizes: the names take the whole width, the facts go under them, the foot scrolls.
    let wraps: Bool

    #if os(macOS)
    var songHeight: CGFloat { 46 }
    var endHeight: CGFloat { 54 }
    var hopHeight: CGFloat { 32 }
    var keySize: KeyBadge.Size { .small }
    #else
    var songHeight: CGFloat { 62 }
    var endHeight: CGFloat { 72 }
    var hopHeight: CGFloat { 40 }
    var keySize: KeyBadge.Size { .regular }
    #endif

    /// Where a line of `size` type sits the star: the middle of its capitals, above the first baseline.
    static func starLine(_ d: ViewDimensions, size: CGFloat) -> CGFloat {
        d[.firstTextBaseline] - size * 0.35
    }
}

private enum RouteLayout {
    /// The star column. It stays 26pt at every text size.
    static let gutter: CGFloat = 26
    /// From the gutter to the words.
    static let gap: CGFloat = 12
    static let margin: CGFloat = 16
}

extension VerticalAlignment {
    /// The line a song's star sits on: the middle of its title's capitals.
    private enum RouteStarLine: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[VerticalAlignment.center] }
    }

    fileprivate static let routeStarLine = VerticalAlignment(RouteStarLine.self)
}

// MARK: - Songs Between

/// "Songs Between  Any 1 2 3 4" in words, the chosen one `ink1` semibold and underlined, the rest `ink2`, with
/// Another Path trailing in gold. No segmented control. VoiceOver reads the words as one adjustable control.
/// Where one line won't hold them, Another Path goes under; at accessibility sizes each part takes its own line.
private struct RouteBetweenLine: View {
    @Binding var between: Int
    let type: RouteType
    let canAskAgain: Bool
    let another: () -> Void

    var body: some View {
        if type.wraps {
            VStack(alignment: .leading, spacing: 4) {
                label
                words
                anotherPath
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    label.padding(.trailing, 10 + Self.wordInset)
                    words
                    Spacer(minLength: 10)
                    anotherPath
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        label.padding(.trailing, 10 + Self.wordInset)
                        words
                    }
                    anotherPath
                }
                VStack(alignment: .leading, spacing: 0) {
                    label
                    words
                    anotherPath
                }
            }
        }
    }

    private var label: some View {
        Text(.routeBetween)
            .font(.system(size: type.label))
            .foregroundStyle(.ink2)
            .lineLimit(type.wraps ? nil : 1)
            .fixedSize(horizontal: !type.wraps, vertical: true)
            .accessibilityHidden(true)
    }

    /// The five words spelled out, not a `ForEach`: they sit inside this row's `ViewThatFits`, whose children SwiftUI's
    /// async renderer resolves off the main thread, and a `ForEach` there runs its main-actor closure from that thread
    /// (it stopped Jot, 2026-12-02; WholeCredit has the story).
    private var words: some View {
        HStack(spacing: 0) {
            wordButton(0)
            wordButton(1)
            wordButton(2)
            wordButton(3)
            wordButton(4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.routeBetween))
        .accessibilityValue(name(between))
        // Voice Control can't swipe it up or down: "tap Songs Between" steps to the next word, as a press on
        // the rating star steps its rating.
        .accessibilityAction { withAnimation(Motion.standard.current) { between = (between + 1) % 5 } }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: between = min(4, between + 1)
            case .decrement: between = max(0, between - 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("route.between")
        // The first word's glyphs, not its target, start where the line does.
        .padding(.leading, -Self.wordInset)
    }

    private func wordButton(_ value: Int) -> some View {
        Button {
            guard between != value else { return }
            withAnimation(Motion.standard.current) { between = value }
            Haptics.selection()
        } label: {
            word(value)
        }
        .buttonStyle(.plain)
    }

    /// Each word's target reaches this far past its glyphs on either side.
    private static let wordInset: CGFloat = 5

    private func name(_ value: Int) -> Text {
        value == 0 ? Text(.routeBetweenAny) : Text(verbatim: String(value))
    }

    /// A word keeps its semibold width whether it's chosen or not, so choosing one moves nothing.
    private func word(_ value: Int) -> some View {
        let chosen = value == between
        return ZStack {
            name(value).fontWeight(.semibold).hidden()
            name(value)
                .fontWeight(chosen ? .semibold : .regular)
                .foregroundStyle(chosen ? Color.ink1 : Color.ink2)
                .overlay(alignment: .bottom) {
                    if chosen {
                        Rectangle()
                            .fill(Color.ink1)
                            .frame(height: 2)
                            .offset(y: 5)
                            .transition(.opacity)
                    }
                }
        }
        .font(.system(size: type.word))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, Self.wordInset)
        .frame(minWidth: 30, minHeight: 44)
        .contentShape(Rectangle())
    }

    private var anotherPath: some View {
        // Words, not shuffle's glyph, which reads as "play in random order" (usability-2, 7).
        Button(action: another) {
            Text(.routeAnother)
                .font(.system(size: type.word, weight: .semibold))
                .foregroundStyle(.goldText)
                .lineLimit(1)
                .fixedSize()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canAskAgain)
        .opacity(canAskAgain ? 1 : 0.4)
        .help(Text(.routeAnother))
        .accessibilityIdentifier("route.another")
    }
}

// MARK: - A song on the path

/// A song on the path: its star in the gutter, the title over the artists, then the key's code and the BPM
/// in fixed trailing columns (under the artists at accessibility sizes). The ends say FROM and TO over the
/// title, and their words change the end (Go to Song); a middle song's words play its preview, as every
/// star does.
private struct RouteSongLine: View {
    enum Role {
        case from
        case middle
        case to
    }

    let song: Song
    let role: Role
    let index: Int
    let type: RouteType
    /// An end's words: change it.
    let change: () -> Void

    @Environment(PreviewPlayer.self) private var player

    private var isEnd: Bool { role != .middle }

    var body: some View {
        let canPlay = player.canPlay(song)
        let isPlaying = player.isPlaying(song.id)
        let star = RouteStar(key: song.effectiveKey, style: isEnd ? .end : .middle, isPlaying: isPlaying, index: index)
        Group {
            if isEnd {
                HStack(alignment: .routeStarLine, spacing: RouteLayout.gap) {
                    if canPlay {
                        Button { player.toggle(song) } label: {
                            // 44pt to touch, from the 26pt gutter.
                            star.contentShape(Rectangle().inset(by: -9))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(player.toggleLabel(for: song, playing: isPlaying)))
                        .accessibilityValue(Text(verbatim: song.display.title))
                        .help(Text(player.toggleLabel(for: song, playing: isPlaying)))
                    } else {
                        star.accessibilityHidden(true)
                    }
                    Button(action: change) {
                        words.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: spokenEnd))
                    // Voice Control: the title the end shows, or its word (From, To).
                    .accessibilityInputLabels([Text(verbatim: song.display.title)] + (endWord.map { [Text($0)] } ?? []))
                    .accessibilityValue(Text(verbatim: spokenFacts))
                    .accessibilityHint(Text(.routePickSong))
                    .accessibilityIdentifier(role == .from ? "route.from" : "route.to")
                }
            } else if canPlay {
                Button { player.toggle(song) } label: {
                    HStack(alignment: .routeStarLine, spacing: RouteLayout.gap) {
                        star
                        words
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: spokenNames))
                .accessibilityInputLabels([Text(verbatim: song.display.title)])
                .accessibilityValue(Text(verbatim: spokenFacts))
                .accessibilityHint(Text(player.toggleLabel(for: song, playing: isPlaying)))
            } else {
                HStack(alignment: .routeStarLine, spacing: RouteLayout.gap) {
                    star.accessibilityHidden(true)
                    words
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spokenNames))
                .accessibilityValue(Text(verbatim: spokenFacts))
            }
        }
        .frame(minHeight: isEnd ? type.endHeight : type.songHeight)
        .padding(.vertical, type.wraps ? 6 : 0)
    }

    private var endWord: LocalizedStringResource? {
        switch role {
        case .from: .jotFrom
        case .to: .routeTo
        case .middle: nil
        }
    }

    @ViewBuilder
    private var words: some View {
        if type.wraps {
            VStack(alignment: .leading, spacing: 4) {
                names
                wrappedFacts
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .routeStarLine, spacing: 8) {
                names
                Spacer(minLength: 8)
                facts
                    .alignmentGuide(.routeStarLine) { RouteType.starLine($0, size: type.facts) }
            }
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let endWord {
                Text(endWord)
                    .textCase(.uppercase)
                    .font(.system(size: type.end, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.ink2)
            }
            Text(verbatim: song.display.title)
                .font(.system(size: type.title, weight: .semibold))
                .foregroundStyle(.ink1)
                .lineLimit(type.wraps ? nil : 1)
                .fixedSize(horizontal: false, vertical: type.wraps)
                .alignmentGuide(.routeStarLine) { RouteType.starLine($0, size: type.title) }
            // The artists wrap rather than cut beside the key and BPM ("Mr. Polska, Ski Aggu & Natte Visstick"
            // was clipped, the audit, 2026-11-18).
            Text(verbatim: song.display.artists)
                .font(.system(size: type.artists))
                .foregroundStyle(.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
    }

    /// The key's code and the BPM in their columns, trailing.
    private var facts: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            KeyBadge(song.effectiveKey, size: type.keySize, songID: song.id)
            bpm
                .frame(minWidth: type.bpmColumn, alignment: .trailing)
        }
    }

    /// Under the artists at accessibility sizes: the code and the BPM from the leading edge, with no column
    /// (a code kept to its column's trailing edge sat a third of the way in).
    private var wrappedFacts: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let key = song.effectiveKey {
                Text(verbatim: KeyName.code(key))
                    .font(.system(size: type.facts, weight: .semibold).monospacedDigit())
                    .foregroundStyle(KeyPalette.color(key, scheme: .dark))
            }
            bpm
        }
    }

    private var bpm: some View {
        Text(verbatim: song.effectiveBPM.map(BPMText.whole) ?? BPMText.blank)
            .font(.system(size: type.facts).monospacedDigit())
            .foregroundStyle(.ink2)
            .lineLimit(1)
    }

    private var spokenNames: String {
        [song.display.title, song.display.artists].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var spokenEnd: String {
        let word = endWord.map { String(localized: $0) }
        return ([word].compactMap { $0 } + [spokenNames]).joined(separator: ", ")
    }

    private var spokenFacts: String {
        [KeyName.accessibilityLabel(song.effectiveKey), BPMText.accessibilityLabel(song.effectiveBPM)].joined(separator: ", ")
    }
}

/// An end with no song yet: a hollow ring in the gutter, its word and "Pick a song". The whole line opens
/// Go to Song.
private struct RouteEmptyEnd: View {
    let end: RouteSheet.End
    let index: Int
    let type: RouteType
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .routeStarLine, spacing: RouteLayout.gap) {
                RouteStar(key: nil, style: .empty, index: index)
                VStack(alignment: .leading, spacing: 2) {
                    Text(end == .from ? .jotFrom : .routeTo)
                        .textCase(.uppercase)
                        .font(.system(size: type.end, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.ink2)
                    Text(.routePickSong)
                        .font(.system(size: type.title))
                        .foregroundStyle(.ink2)
                        .alignmentGuide(.routeStarLine) { RouteType.starLine($0, size: type.title) }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(minHeight: type.endHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(end == .from ? .jotFrom : .routeTo))
        .accessibilityValue(Text(.routePickSong))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("route.\(end.rawValue)")
    }
}

/// Between two ends with no path: room for the dashed line, and what's wrong beside it.
private struct RouteGapLine: View {
    let note: LocalizedStringResource?
    let type: RouteType

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: RouteLayout.gutter + RouteLayout.gap)
            if let note {
                Text(note)
                    .font(.system(size: type.note))
                    .foregroundStyle(.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 14)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: type.wraps ? 56 : 48)
    }
}

// MARK: - Between two songs

/// The hop between two songs, under the title column. A proven link shows its relation in words
/// ("Key +1, +1.6%") beside its rating star. A new one leads with the mix check's word in its band colour,
/// then the relation ("Should work, key +1, +0.8%"), with Jot trailing in gold. An idea uses a dashed line.
private struct RouteHopLine: View {
    enum Link {
        case proven(rating: Int, transition: StarhopCore.Transition?)
        case idea(rating: Int, transition: StarhopCore.Transition?)
        case new(MixCheckResult?)
    }

    let index: Int
    let state: Link
    let from: Song?
    let to: Song?
    let type: RouteType
    let isJotted: Bool
    let jot: () -> Void

    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: RouteLayout.gutter + RouteLayout.gap)
            if type.wraps {
                VStack(alignment: .leading, spacing: 2) {
                    words
                    trailing
                }
                Spacer(minLength: 0)
            } else {
                HStack(spacing: 8) {
                    words
                        .frame(maxWidth: .infinity, alignment: .leading)
                    trailing
                }
            }
        }
        .frame(minHeight: type.hopHeight)
        .padding(.vertical, type.wraps ? 6 : 0)
    }

    @ViewBuilder
    private var words: some View {
        if let from, let to {
            switch state {
            case let .proven(rating, transition):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RelationWords(from: from, to: to, transition: transition, wraps: type.wraps, font: .system(size: type.hop))
                        .layoutPriority(1)
                    RatingStarMark(rating)
                }
            case let .idea(rating, transition):
                // An idea says so, as the set page's line and the Song page's rows do: the relation, the bulb
                // and "Idea" in `ink2`, then its rating. The dashed line alone read as a new link (the gate).
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RelationWords(from: from, to: to, transition: transition, wraps: type.wraps, font: .system(size: type.hop))
                        .layoutPriority(1)
                    ideaMark
                    RatingStarMark(rating)
                }
            case let .new(check):
                if let check, let band = MixCheckText.bandWord(check) {
                    Text(Self.text(band: band, check: check, from: from, to: to, size: type.hop, in: environment))
                        .lineLimit(type.wraps ? nil : 1)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(Text(verbatim: Self.spoken(band: band, from: from, to: to)))
                } else {
                    RelationWords(from: from, to: to, wraps: type.wraps, font: .system(size: type.hop))
                }
            }
        }
    }

    /// Jot on a new link, "Jotted" once it's in (and on an idea jotted here). The word keeps the room the
    /// longer one needs, so the words beside it don't move when it changes.
    @ViewBuilder
    private var trailing: some View {
        if isNew || isJotted {
            ZStack(alignment: type.wraps ? .leading : .trailing) {
                jottedLabel.hidden()
                Text(.routeHopJot).font(.system(size: type.hop, weight: .semibold)).hidden()
                if isJotted {
                    jottedLabel
                        .transition(.opacity)
                } else {
                    Button(action: jot) {
                        Text(.routeHopJot)
                            .font(.system(size: type.hop, weight: .semibold))
                            .foregroundStyle(.goldText)
                            // The word's right edge on the BPM column's, its target reaching in from there.
                            .frame(minWidth: 44, minHeight: 44, alignment: type.wraps ? .leading : .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(Text(.routeHopJot))
                    .accessibilityValue(spokenPair)
                    .accessibilityIdentifier("route.hop.jot.\(index)")
                    .transition(.opacity)
                }
            }
            .fixedSize()
        }
    }

    private var isNew: Bool {
        if case .new = state { true } else { false }
    }

    /// The bulb and "Idea" in `ink2`, at the hop's size: the Song page's row's mark (`TransitionRow`).
    private var ideaMark: some View {
        HStack(spacing: 2) {
            Image(systemName: "lightbulb")
            Text(.transitionStatusIdea)
        }
        .font(.system(size: type.hop))
        .foregroundStyle(.ink2)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.transitionStatusIdea))
    }

    private var jottedLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark")
                .imageScale(.small)
                // The word says it; the tick would read as "Selected".
                .accessibilityHidden(true)
            Text(.routeHopJotted)
        }
        .font(.system(size: type.hop, weight: .semibold))
        .foregroundStyle(.ink2)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var spokenPair: Text {
        guard let from, let to else { return Text(verbatim: "") }
        return Text(.routeChainName(from.display.title, to.display.title))
    }

    /// "Should work, key +1, +0.8%": the band's word semibold in its colour, then the relation in `ink2`.
    /// Both runs carry their colour resolved here: an asset colour in an attributed string reads as its
    /// light variant to the accessibility audit (`MixCheckSummary`).
    static func text(
        band: LocalizedStringResource, check: MixCheckResult, from: Song, to: Song, size: CGFloat,
        in environment: EnvironmentValues
    ) -> AttributedString {
        var word = AttributedString(String(localized: band))
        word.font = .system(size: size, weight: .semibold)
        word.foregroundColor = Color(MixCheckText.color(check.band).resolve(in: environment))
        let relation = RelationWords.words(from: from, to: to, transition: nil)
        guard !relation.isEmpty else { return word }
        // After the band's comma the relation starts in lower case: "Should work, key +1".
        var rest = AttributedString(", " + relation.prefix(1).lowercased() + relation.dropFirst())
        rest.font = .system(size: size).monospacedDigit()
        rest.foregroundColor = Color(Color.ink2.resolve(in: environment))
        return word + rest
    }

    static func spoken(band: LocalizedStringResource, from: Song, to: Song) -> String {
        let key = Camelot.keyRelation(from.effectiveKey, to.effectiveKey)
        let tempo = Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
        let relation = RelationWords.accessibilityLabel(key: key, tempo: tempo)
        let word = String(localized: band)
        return relation.isEmpty ? word : word + ", " + relation
    }
}

// MARK: - Stars and the line

/// A song's star in the gutter, as the Star Map draws it: a dot in its key colour with a soft glow of its
/// own colour. The ends' are 12pt in a 22pt `ink1` ring, the middle ones 10pt; an end with no song is a
/// hollow `ink3` ring. While its preview plays the star breathes (1 to 1.25 over 1.2s, none with Reduce
/// Motion) and wears the playing ring in gold. Its centre goes up as a preference, for the line.
private struct RouteStar: View {
    enum Style {
        case end
        case middle
        case empty

        /// How far the line stops short of the star's centre.
        var clearance: CGFloat {
            switch self {
            case .end: 13
            case .middle: 8
            case .empty: 9
            }
        }
    }

    let key: MusicalKey?
    let style: Style
    var isPlaying = false
    let index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let color = key.map { KeyPalette.color($0, scheme: colorScheme) } ?? Color.ink3
        let ring: CGFloat = contrast == .increased ? 2 : 1.5
        ZStack {
            switch style {
            case .end:
                Circle()
                    .strokeBorder(isPlaying ? Color.starGold : Color.ink1, lineWidth: ring)
                    .frame(width: 22, height: 22)
                dot(color, diameter: 12)
            case .middle:
                if isPlaying {
                    Circle()
                        .strokeBorder(Color.starGold, lineWidth: ring)
                        .frame(width: 20, height: 20)
                        .transition(.opacity)
                }
                dot(color, diameter: 10)
            case .empty:
                Circle()
                    .strokeBorder(contrast == .increased ? Color.ink2 : Color.ink3, lineWidth: ring)
                    .frame(width: 14, height: 14)
            }
        }
        .frame(width: RouteLayout.gutter, height: RouteLayout.gutter)
        .anchorPreference(key: StarCenters.self, value: .center) { [index: $0] }
        .animation(.easeOut(duration: 0.2), value: isPlaying)
    }

    @ViewBuilder
    private func dot(_ color: Color, diameter: CGFloat) -> some View {
        let dot = Circle()
            .fill(color)
            .frame(width: diameter, height: diameter)
            .shadow(color: color.opacity(0.9), radius: 5)
        if isPlaying, !reduceMotion {
            dot.phaseAnimator([false, true]) { content, out in
                content.scaleEffect(out ? 1.25 : 1)
            } animation: { _ in
                .easeInOut(duration: 1.2)
            }
        } else {
            dot
        }
    }
}

/// The stars' centres, by their place on the path.
private struct StarCenters: PreferenceKey {
    static var defaultValue: [Int: Anchor<CGPoint>] { [:] }

    static func reduce(value: inout [Int: Anchor<CGPoint>], nextValue: () -> [Int: Anchor<CGPoint>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// One piece of the gutter's line, star to star.
private struct GutterSegment {
    let from: Int
    let to: Int
    let fromColor: Color
    let toColor: Color
    let dashed: Bool
    /// Where the line stops short of each star.
    let gapFrom: CGFloat
    let gapTo: CGFloat
}

/// The hop line down the gutter, behind the path: key colour into key colour, solid or dashed.
private struct GutterLines: View {
    let segments: [GutterSegment]
    let centers: [Int: Anchor<CGPoint>]

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let points = centers.mapValues { proxy[$0] }
            let width: CGFloat = contrast == .increased ? 2.5 : 2
            Canvas { context, _ in
                for segment in segments {
                    guard let a = points[segment.from], let b = points[segment.to] else { continue }
                    let start = CGPoint(x: a.x, y: a.y + segment.gapFrom)
                    let end = CGPoint(x: b.x, y: b.y - segment.gapTo)
                    guard end.y > start.y else { continue }
                    var line = Path()
                    line.move(to: start)
                    line.addLine(to: end)
                    context.stroke(
                        line,
                        with: .linearGradient(Gradient(colors: [segment.fromColor, segment.toColor]), startPoint: start, endPoint: end),
                        style: StrokeStyle(lineWidth: width, lineCap: .round, dash: segment.dashed ? [3, 5] : [])
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Puts Find a Path's sheet on a window.
struct RouteHost: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .sheet(item: $app.routeRequest) { request in
                RouteSheet(request: request)
                    .preferredColorScheme(.dark)
                    // Its saves ask the free plan, over it.
                    .presentsPlans()
            }
    }
}
