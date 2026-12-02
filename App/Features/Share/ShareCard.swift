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

    var songIDs: [String] { rows.map(\.id) }
    var numbered: Bool { !isPath || rows.count > 6 }
    var details: ShareCardDetails { ShareCardDetails(isPath: isPath, tempos: rows.map(\.bpm)) }

    /// The link the picture's message sends. The pair card sends its pair's, as a path of two (`PairCard.path`),
    /// through here too, so one function says where a shared picture leads.
    var link: URL { Self.storeLink }

    init?(path songs: [Song]) {
        guard songs.count >= 2, let first = songs.first, let last = songs.last else { return nil }
        title = String(localized: .routeChainName(first.display.title, last.display.title))
        destination = last.display.title
        fallback = String(localized: .chainDefaultName)
        isPath = true
        rows = songs.map(Row.init)
    }

    init?(setlist: Setlist, songs: [Song]) {
        guard songs.count >= 2 else { return nil }
        isPath = setlist.kind == .chain
        destination = nil
        fallback = String(localized: isPath ? .chainDefaultName : .setDefaultName)
        title = ExportedSet.displayName(for: setlist, untitledName: fallback)
        rows = songs.map(Row.init)
    }

    @MainActor var subtitle: LocalizedStringResource {
        switch details.summary {
        case let .mixes(count): .shareCardPathMixes(count)
        case let .path(count, first, last): .shareCardPathSummary(mixes: count, BPMText.whole(first), BPMText.whole(last))
        case let .songs(count): .shareCardSetSongs(count)
        case let .setTempo(count, bpm): .shareCardSetSummaryOne(songs: count, BPMText.whole(bpm))
        case let .setRange(count, low, high): .shareCardSetSummary(songs: count, BPMText.whole(low), BPMText.whole(high))
        }
    }
}
