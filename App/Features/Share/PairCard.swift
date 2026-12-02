import StarhopCore
import SwiftUI

/// The pair card's words (docs/design/pair-card.md): two songs, the question as its title ("Will Glasshouse
/// mix into Low Orbit?"), and the app's answer in the app's own words, exactly as the Song page's Try Next row
/// says it (`MixCheckSummary`): the band's word and its reason, the trick first and the basis last. A saved
/// transition that's been tested, played or rated is Proven instead, with its rating and its technique.
struct PairCard: Hashable {
    enum Verdict: Hashable {
        /// The mix check's band, Should work to Unlikely.
        case band(MixBand)
        /// A transition that's been tried, with its rating (0 to 5).
        case proven(rating: Int)
    }

    let fromID: String
    let toID: String
    let fromTitle: String
    let toTitle: String
    let verdict: Verdict
    /// The verdict as the app says it: the band's word ("Needs a trick"), or "Proven".
    let word: String
    /// The line under the verdict: the band's reason; for a proven pair its technique ("Echo Out"), or nothing.
    let reason: String
    /// The two songs as a path: what the message's link carries (`ShareCard.link`).
    let path: ShareCard

    var songIDs: [String] { [fromID, toID] }

    /// "Will Glasshouse mix into Low Orbit?"
    var title: String { String(localized: .pairCardTitle(fromTitle, toTitle)) }

    /// "Glasshouse into Low Orbit.png"
    var fileName: String {
        ExportFileName.make(String(localized: .pairCardName(fromTitle, toTitle)), extension: "png", fallback: path.fallback)
    }

    /// "Will these mix? Made with Starhop:" and the share link for the two songs as a path (share-links.md),
    /// built by the share card's own `link(places:aspect:in:)`.
    func message(link: URL) -> Text {
        Text(verbatim: String(localized: .pairCardMessage) + " " + link.absoluteString)
    }

    /// A pair as the mix check answers it, the Try Next row's own result. Nil for a pair it has nothing to say
    /// about, and for a proven one, which a saved transition says itself (`make(_:in:)`).
    init?(from: Song, to: Song, result: MixCheckResult) {
        guard result.band != .proven, let word = MixCheckText.bandWord(result) else { return nil }
        // The row's reason follows "Needs a trick: "; on the card it's a line of its own, so it starts with a
        // capital, as the mix check's line does when it stands alone (`MixCheckText.line`).
        let reason = MixCheckText.reason(result, from: from, to: to)
        self.init(
            from: from, to: to, verdict: .band(result.band), word: String(localized: word),
            reason: reason.prefix(1).uppercased() + reason.dropFirst()
        )
    }

    private init?(from: Song, to: Song, verdict: Verdict, word: String, reason: String) {
        guard let path = ShareCard(path: [from, to]) else { return nil }
        fromID = from.id
        toID = to.id
        fromTitle = from.display.title
        toTitle = to.display.title
        self.verdict = verdict
        self.word = word
        self.reason = reason
        self.path = path
    }

    /// A saved transition, from its first song to its second.
    @MainActor
    static func make(_ transition: StarhopCore.Transition, in library: LibraryModel) -> PairCard? {
        guard let from = library.song(transition.from), let to = library.song(transition.to) else { return nil }
        return make(transition, from: from, to: to, in: library)
    }

    /// Two songs: the saved transition from one into the other if there is one, else the mix check as Try Next
    /// asks it.
    @MainActor
    static func make(from: Song, to: Song, in library: LibraryModel) -> PairCard? {
        if let saved = library.graph.outEdges(from.id).first(where: { $0.to == to.id })?.transition {
            return make(saved, from: from, to: to, in: library)
        }
        return PairCard(from: from, to: to, result: MixCheck.check(from: from, to: to, context: library.mixContext))
    }

    /// Proven once it's been tested, played or rated, with the technique as its reason. An idea not yet tried
    /// shows the mix check's band, asked as if it weren't saved, in the keys it plays the songs in.
    @MainActor
    private static func make(_ transition: StarhopCore.Transition, from: Song, to: Song, in library: LibraryModel) -> PairCard? {
        if MapText.isProven(transition) {
            let technique = transition.technique.map { String(localized: Technique.title($0)) } ?? ""
            return PairCard(
                from: from, to: to, verdict: .proven(rating: transition.rating.value),
                word: String(localized: .pairCardProven), reason: technique
            )
        }
        var context = library.mixContext
        context.graph = TransitionGraph(library.transitions.filter { !$0.joins(from.id, to.id) })
        context.fromKey = transition.fromKey
        context.toKey = transition.toKey
        return PairCard(from: from, to: to, result: MixCheck.check(from: from, to: to, context: context))
    }
}

private extension StarhopCore.Transition {
    /// Whether this transition leads from `a` into `b`: one way, or either way for a mashup.
    func joins(_ a: String, _ b: String) -> Bool {
        (from == a && to == b) || (kind == .mashup && from == b && to == a)
    }
}
