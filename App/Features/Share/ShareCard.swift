import StarhopCore
import SwiftUI

/// The running order and words for one image, shared by the menu and the Debug export.
struct ShareCard: Hashable {
    /// App Store Connect's provider token for the campaign link (Analytics, Campaigns; docs/marketing/playbook/operations.md).
    static let providerToken = "129157358"
    static let storeLink = ShareCardDetails.storeLink(providerToken: providerToken)
    static let size = CGSize(width: 360, height: 640)
    static let scale: CGFloat = 3

    struct Row: Hashable {
        let id: String
        let title: String
        let key: MusicalKey?
        let bpm: Double?

        init(_ song: Song) {
            id = song.id
            title = song.display.title
            key = song.effectiveKey
            bpm = song.effectiveBPM.flatMap { $0.isFinite ? $0 : nil }
        }
    }

    let title: String
    /// A path's last song, which a two-line title keeps whole on its second line ("Lemonade Lido to" over
    /// "Last Tram Home"). Nil for sets and chains, whose names wrap at words.
    let destination: String?
    let fallback: String
    let isPath: Bool
    let rows: [Row]
    /// What the card's link carries of each song (`SharedSelection.Song`), places to come from its render.
    let shared: [SharedSelection.Song]
    /// A set is a set; a path from Find a Path, or a chain, is a path (docs/design/share-links.md, The JSON;
    /// the lead, 2026-12-01: a chain goes as a path under its own name).
    let linkKind: SharedSelection.Kind

    var songIDs: [String] { rows.map(\.id) }
    var numbered: Bool { !isPath || rows.count > 6 }
    var details: ShareCardDetails { ShareCardDetails(isPath: isPath, tempos: rows.map(\.bpm)) }

    init?(path songs: [Song]) {
        guard songs.count >= 2, let first = songs.first, let last = songs.last else { return nil }
        title = String(localized: .routeChainName(first.display.title, last.display.title))
        destination = last.display.title
        fallback = String(localized: .chainDefaultName)
        isPath = true
        rows = songs.map(Row.init)
        shared = songs.map { $0.shared() }
        linkKind = .path
    }

    init?(setlist: Setlist, songs: [Song]) {
        guard songs.count >= 2 else { return nil }
        isPath = setlist.kind == .chain
        destination = nil
        fallback = String(localized: isPath ? .chainDefaultName : .setDefaultName)
        title = ExportedSet.displayName(for: setlist, untitledName: fallback)
        rows = songs.map(Row.init)
        shared = songs.map { $0.shared() }
        linkKind = isPath ? .path : .set
    }

    /// The card's share link: its songs at `places` (each star's place on the card's map band, 0 to 1; nil
    /// for one the render didn't place) in a band `aspect` as tall as it's wide, linked in order with the
    /// techniques the library has saved between them. With any place missing, the link lays the stars out from
    /// the songs and links alone.
    @MainActor
    func link(places: [MapPoint?] = [], aspect: Double? = nil, in library: LibraryModel) -> URL {
        var selection = ShareMessage.selection(kind: linkKind, name: title, songIDs: songIDs, songs: shared, in: library)
        if places.count == selection.songs.count, places.allSatisfy({ $0 != nil }) {
            for index in selection.songs.indices { selection.songs[index].place = places[index] }
            selection.aspect = aspect
        }
        return SharedLink.url(for: selection.placed())
    }

    @MainActor var subtitle: LocalizedStringResource {
        details.words
    }
}

extension ShareCardDetails {
    /// The card's summary in words: "4 mixes, 127 to 124 BPM" for a path, "12 songs, 115 to 130 BPM" for a set.
    /// The shared sheet says the same under its title.
    @MainActor var words: LocalizedStringResource {
        switch summary {
        case let .mixes(count): .shareCardPathMixes(count)
        case let .path(count, first, last): .shareCardPathSummary(mixes: count, BPMText.whole(first), BPMText.whole(last))
        case let .songs(count): .shareCardSetSongs(count)
        case let .setTempo(count, bpm): .shareCardSetSummaryOne(songs: count, BPMText.whole(bpm))
        case let .setRange(count, low, high): .shareCardSetSummary(songs: count, BPMText.whole(low), BPMText.whole(high))
        }
    }
}

/// The words that go with a shared set or path: "Made with Starhop:" and its share link, in the share sheet's
/// message with a card and on the last line of a text set sheet (docs/design/share-links.md, The message).
enum ShareMessage {
    static func text(_ link: URL) -> String {
        String(localized: .shareCardMessage) + " " + link.absoluteString
    }

    /// Songs as a link carries them (`shared`, by their library IDs `songIDs`), each linked to the next with the
    /// technique the library has saved between them, if any.
    @MainActor
    static func selection(
        kind: SharedSelection.Kind, name: String, songIDs: [String], songs: [SharedSelection.Song], in library: LibraryModel
    ) -> SharedSelection {
        SharedSelection.running(kind: kind, name: name, songs: songs) { from, to in
            library.transition(TransitionID.make(from: songIDs[from], to: songIDs[to], kind: .transition))?.technique
        }
    }
}
