import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Find a Path (Nick, 2026-11-17): pick any two songs and Starhop suggests a way to hop between them through
/// the library, a little different each time you ask. "Songs between" sets how long the walk is (Any picks
/// the shortest good one); Another Path asks again with a new seed. A path can be kept as a chain, or its
/// new links jotted as ideas, so the suggestion becomes something to try.
///
/// The engine is `RouteFinder` (StarhopCore/Routes): key, tempo and energy, with a strong pull towards
/// transitions already saved. Each hop shows the picker's chips (Relative, +6%), "Saved" for a link that's
/// already yours, and the energy step.
struct RouteSheet: View {
    let request: AppModel.RouteRequest

    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppModel.self) private var app
    @Environment(\.proGate) private var proGate
    @Environment(\.dismiss) private var dismiss

    @State private var fromID: String?
    @State private var toID: String?
    @State private var between: Int = 0
    @State private var seed: UInt64 = 1
    @State private var picking: End?
    @State private var didStart = false
    @State private var didSave = false
    /// The paths already shown for these ends: Another Path skips them while there's anything else.
    @State private var seen: [[String]] = []
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At accessibility sizes the names wrap rather than clip.
    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    enum End: String, Identifiable {
        case from
        case to

        var id: String { rawValue }
    }

    /// The suggestion for what's chosen: the first route the finder returns.
    private var route: Route? {
        guard let fromID, let toID, fromID != toID else { return nil }
        let hops: ClosedRange<Int>? = between == 0 ? nil : (between + 1)...(between + 1)
        let found = RouteFinder.routes(
            from: fromID, to: toID, songs: library.songs, transitions: library.transitions,
            hops: hops, seed: seed, count: 6
        )
        return found.first { !seen.contains($0.songIDs) } ?? found.first
    }

    var body: some View {
        let route = route
        Group {
            #if os(iOS)
            NavigationStack {
                content(route)
                    .navigationTitle(Text(.routeTitle))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { dismiss() }
                        }
                    }
            }
            #else
            VStack(spacing: 0) {
                Text(.routeTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                content(route)
                Divider()
                HStack {
                    Spacer()
                    Button(role: .close) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                .buttonStyle(.glass)
                .padding(12)
            }
            // 640 tall, as the Mac's other sheets: 760 ran past the foot of a 1280×800 window, cutting Close
            // (Nick pass, 504 dry run). The path scrolls above the actions, which stay at the foot.
            .frame(width: 540, height: 640)
            #endif
        }
        .background(Color.nightNavy)
        .onAppear(perform: start)
        .sheet(item: $picking) { end in
            GoToSongView(style: .sheet) { id in
                if end == .from { fromID = id } else { toID = id }
                seed = 1
                seen = []
                didSave = false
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
        if fromID == nil { picking = .from } else if toID == nil { picking = .to }
    }

    // MARK: - Content

    private func content(_ route: Route?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 8) {
                    endButton(.from)
                    endButton(.to)
                }
                betweenPicker
                if let route {
                    path(route)
                    if wraps {
                        actionsRow(route)
                    }
                } else if fromID != nil, toID != nil {
                    Text(fromID == toID ? .routeSameSong : .routeNone)
                        .font(.subheadline)
                        .foregroundStyle(.ink2)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 24)
                }
            }
            .padding(16)
        }
        .scrollContentBackground(.hidden)
        // A hard edge under the actions: the soft one dimmed the last song's artists as they passed beneath,
        // and the iPad's audit failed on their contrast (SprintTests.testFindAPath, 2026-11-25).
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        // The actions stay in reach at the foot of the sheet, over the path as it scrolls: on iPad the form
        // sheet put Save as Chain below the fold (audit 2026-11-18 night).
        // Not at accessibility sizes: there three buttons would take half the screen, so they scroll with the
        // path instead.
        .safeAreaBar(edge: .bottom) {
            if let route, !wraps {
                actionsRow(route)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
        }
    }

    private func endButton(_ end: End) -> some View {
        let song = (end == .from ? fromID : toID).flatMap { library.song($0) }
        return Button {
            picking = end
        } label: {
            Group {
                if wraps, let song {
                    // At accessibility sizes the names get the row's whole width under the label, art and key:
                    // beside them the title broke a letter to a line (audit 2026-11-18 night).
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            endLabel(end)
                            ArtworkView(template: song.artworkURL, size: 40, key: song.effectiveKey, cornerRadius: 6)
                            Spacer(minLength: 0)
                            KeyBadge(song.effectiveKey, size: .small, songID: song.id)
                            chevron
                        }
                        names(song)
                    }
                } else {
                    HStack(spacing: 12) {
                        endLabel(end)
                        if let song {
                            ArtworkView(template: song.artworkURL, size: 40, key: song.effectiveKey, cornerRadius: 6)
                            names(song)
                            Spacer(minLength: 0)
                            KeyBadge(song.effectiveKey, size: .small, songID: song.id)
                        } else {
                            Text(.routePickSong)
                                .foregroundStyle(.ink2)
                            Spacer(minLength: 0)
                        }
                        chevron
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, wraps ? 8 : 0)
            .frame(minHeight: 56)
            .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("route.\(end.rawValue)")
    }

    private func endLabel(_ end: End) -> some View {
        Text(end == .from ? .jotFrom : .routeTo)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.ink2)
            .fixedSize()
            .frame(minWidth: 44, alignment: .leading)
    }

    private func names(_ song: Song) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: song.display.title).font(.body.weight(.semibold)).lineLimit(wraps ? nil : 1)
            // The artists wrap rather than cut beside the badge: a long credit takes a second line
            // (the audit, 2026-11-18: "Tiësto, Jonas Blue & Rita Ora" was clipped).
            Text(verbatim: song.display.artists).font(.subheadline).foregroundStyle(.ink2)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.up.chevron.down")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.ink3)
    }

    /// Any, 1, 2, 3 or 4 songs between. On the Mac in the night's own segments, not the person's system
    /// accent (`NightSegmented`).
    @ViewBuilder
    private var betweenControl: some View {
        #if os(macOS)
        NightSegmented(
            options: [(value: 0, title: Text(.routeBetweenAny))]
                + (1...4).map { (value: $0, title: Text(verbatim: String($0))) },
            selection: $between,
            label: Text(.routeBetween)
        )
        #else
        Picker(selection: $between) {
            Text(.routeBetweenAny).tag(0)
            ForEach(1...4, id: \.self) { count in
                Text(verbatim: String(count)).tag(count)
            }
        } label: {
            Text(.routeBetween)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        #endif
    }

    private var betweenPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(.routeBetween)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink2)
            // At accessibility sizes Another Path goes under the picker: side by side they ran past the
            // sheet's edges (audit 2026-11-18 night).
            (wraps ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))) {
            betweenControl
            .onChange(of: between) {
                seed = 1
                seen = []
                didSave = false
            }
                // Another Path changes what's above it, so it sits with Songs Between (nav gate, note 3).
                Button {
                    if let route { seen.append(route.songIDs) }
                    withAnimation(Motion.standard.current) { seed &+= 1 }
                    didSave = false
                    Haptics.selection()
                } label: {
                    // Words, not shuffle's glyph, which reads as "play in random order" (usability-2, 7).
                    Text(.routeAnother)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.goldText)
                .disabled(route == nil)
                .help(Text(.routeAnother))
                .accessibilityIdentifier("route.another")
            }
        }
    }

    /// The path, song by song, with each hop's chips between them.
    private func path(_ route: Route) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(route.songIDs.enumerated()), id: \.offset) { index, id in
                if let song = library.song(id) {
                    RouteSongRow(song: song, isEnd: index == 0 || index == route.songIDs.count - 1)
                }
                if index < route.hops.count {
                    RouteHopRow(hop: route.hops[index], from: library.song(route.hops[index].from), to: library.song(route.hops[index].to))
                }
            }
        }
        .padding(12)
        .background(Color.surface1.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .id(route.id)
        .transition(.opacity)
        .animation(Motion.standard, value: route.id)
    }

    /// Save as Chain leads (a `starGold` fill); Jot the Links is the secondary beside it, and Show in
    /// Star Map draws the path on the sky (the app says "Star Map" everywhere, usability-2, 7).
    private func actionsRow(_ route: Route) -> some View {
        VStack(spacing: 10) {
        Button {
            // To the sky, not the tree: the path draws on there, across the stars.
            app.mapPath.removeAll()
            app.section = .map
            app.skyRoute = route.songIDs
            dismiss()
        } label: {
            Label { Text(.commandShowOnMap) } icon: { Image.symbol(Image.hopSymbolName) }
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        // Secondary (surface2, ink1, a gold glyph): Save as Chain is the one gold fill (desk 2026-11-17-
        // whole-app, item 3).
        .buttonStyle(.secondary)
        .accessibilityIdentifier("route.showInSky")
        // One under the other at accessibility sizes, where two side by side didn't fit their words.
        (wraps ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
            Button {
                saveChain(route)
            } label: {
                Label { Text(.routeSaveChain) } icon: { Image(systemName: "link") }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.goldInk)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.starGold, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier("route.saveChain")
            Button {
                jotLinks(route)
            } label: {
                Label { Text(didSave ? .jotSaved : .routeJotLinks) } icon: {
                    Image(systemName: didSave ? "checkmark" : "square.and.pencil")
                }
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.secondary)
            .disabled(didSave || newLinks(route).isEmpty)
        }
        }
    }

    // MARK: - Saving

    /// The hops that aren't saved transitions yet.
    private func newLinks(_ route: Route) -> [Route.Hop] {
        route.hops.filter { hop in
            !hop.reasons.contains { if case .savedTransition = $0 { true } else { false } }
        }
    }

    /// Jot These Links: each new hop goes in as an idea, all in one undo step.
    private func jotLinks(_ route: Route) {
        let links = newLinks(route)
        // Each is a new transition for the free plan's 20.
        guard proGate(.newTransitions(links.count)) else { return }
        actions.undoManager?.beginUndoGrouping()
        for hop in links {
            actions.addTransition(from: hop.from, to: hop.to)
        }
        actions.undoManager?.endUndoGrouping()
        didSave = true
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

/// A song on the path: art, title and artists, key and BPM; the two ends a little brighter.
private struct RouteSongRow: View {
    let song: Song
    let isEnd: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            PreviewButton(song: song, style: .artwork, artSize: 44)
            // The names and the facts read as one element beside the preview button: on its own the key's
            // code, words now with no badge around them, was an element 19pt wide (the audit, 2026-11-28).
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: song.display.title)
                        .font(isEnd ? .body.weight(.semibold) : .body)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    // The artists wrap rather than cut beside the key and BPM ("Mr. Polska, Ski Aggu & Natte
                    // Visstick" was clipped, the audit, 2026-11-18).
                    Text(verbatim: song.display.artists)
                        .font(.subheadline)
                        .foregroundStyle(.ink2)
                }
                Spacer(minLength: 8)
                SongRowFacts(song: song)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(minHeight: 52)
    }
}

/// Between two songs on the path: the hop's line, and why it works.
private struct RouteHopRow: View {
    let hop: Route.Hop
    let from: Song?
    let to: Song?

    private var saved: (flames: Int, status: TransitionStatus)? {
        for reason in hop.reasons {
            if case let .savedTransition(_, flames, status, _) = reason { return (flames, status) }
        }
        return nil
    }

    private var energyStep: Int? {
        for reason in hop.reasons {
            if case let .energy(step, _) = reason, step != 0 { return step }
        }
        return nil
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Gold for a link he already has; otherwise the two keys' colours, the way Jot draws its hop.
    @ViewBuilder
    private var hopLine: some View {
        if saved != nil {
            Rectangle().fill(Color.goldText)
        } else {
            Rectangle().fill(LinearGradient(colors: [color(from), color(to)], startPoint: .top, endPoint: .bottom))
        }
    }

    private func color(_ song: Song?) -> Color {
        guard let key = song?.effectiveKey else { return .ink3 }
        return KeyPalette.color(key, scheme: colorScheme)
    }

    var body: some View {
        HStack(spacing: 10) {
            hopLine
                .frame(width: 2, height: 28)
                .padding(.leading, 21)
                .accessibilityHidden(true)
            // At accessibility sizes the words, the energy step and the flames go one under the other.
            (dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))) {
            if let from, let to {
                RelationWords(from: from, to: to, wraps: true)
            }
            if let step = energyStep {
                // Words beside the relation's, in their font and ink, with no capsule (docs/design/rows.md, 3;
                // desk 2026-11-17-whole-app, item 4).
                Text(.routeEnergyStep(step > 0 ? "+\(step)" : RelationWords.minus + "\(-step)"))
                    .font(.footnote.monospacedDigit())
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(.ink2)
            }
            if let saved, saved.flames > 0 {
                Flames(saved.flames)
            }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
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
                    #if os(iOS)
                    .presentationDetents([.large])
                    .presentationSizing(.form)
                    #endif
                    // Its saves ask the free plan, over it.
                    .presentsPlans()
            }
    }
}
