import StarhopCore
import SwiftUI

/// The week card, "This week in Starhop" (docs/design/week-card.md): the share card's sibling for the transitions
/// saved in the last seven days, for a DJ to post a week of practice. What it counts is `WeekSummary`'s; this is
/// what the card shows of it. Free, never behind Pro, and offered only when the week has a save.
struct WeekCard: Hashable {
    /// The best new mix: its two songs and its points.
    struct Best: Hashable {
        let fromID: String
        let toID: String
        let fromTitle: String
        let toTitle: String
        let rating: Int
    }

    /// A transition saved this week, drawn as a lit hop.
    struct Hop: Hashable {
        let from: String
        let to: String
    }

    /// The App Store link the message carries (a week isn't a set, so no share link).
    static let storeLink = ShareCardDetails.storeLink(providerToken: ShareCard.providerToken, campaign: "weekcard")

    /// When the card was asked for: its week ends here.
    let now: Date
    let saved: Int
    let tried: Int
    let songs: Int
    let sets: Int
    let best: Best?
    /// The stars at full strength: the songs added this week and both songs of each transition saved.
    let litSongIDs: Set<String>
    let hops: [Hop]

    /// The card for `summary`, with titles from `title(id)`. Nil for a week with nothing saved.
    init?(_ summary: WeekSummary, title: (String) -> String?) {
        guard summary.hasSave else { return nil }
        now = summary.now
        saved = summary.savedCount
        tried = summary.tried
        songs = summary.songsAdded.count
        sets = summary.setsMade
        best = summary.best.flatMap { best in
            guard let from = title(best.from), let to = title(best.to) else { return nil }
            return Best(fromID: best.from, toID: best.to, fromTitle: from, toTitle: to, rating: best.rating.value)
        }
        litSongIDs = summary.litSongIDs
        hops = summary.saved.map { Hop(from: $0.from, to: $0.to) }
    }

    /// The library's week ending `now`, or nil when nothing was saved in it.
    @MainActor
    static func make(in library: LibraryModel, now: Date) -> WeekCard? {
        let summary = WeekSummary(songs: library.songs, transitions: library.transitions, setlists: library.setlists, now: now)
        return WeekCard(summary) { library.song($0)?.display.title }
    }

    /// Whether to offer the card: the week ending `now` has a transition saved, and the library is the person's
    /// own (nothing shares from the sample sky). Cheap enough for a menu to ask as it draws.
    @MainActor
    static func isOffered(in library: LibraryModel, now: Date) -> Bool {
        !library.isSample && WeekSummary.hasSave(in: library.transitions, now: now) { library.song($0) != nil }
    }

    // MARK: - Words

    /// The week's first and last day, "Nov 25" and "Dec 1", in `locale`'s short month and day.
    static func days(endingAt now: Date, locale: Locale) -> (first: String, last: String) {
        var calendar = Calendar.current
        calendar.locale = locale
        let days = WeekSummary.days(endingAt: now, in: calendar)
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()
        return (days.first.formatted(style), days.last.formatted(style))
    }

    /// "Starhop week to Dec 1.png"
    static func fileName(endingAt now: Date, locale: Locale) -> String {
        let last = days(endingAt: now, locale: locale).last
        return ExportFileName.make(
            String(localized: .weekCardFileName(last)), extension: "png", fallback: String(localized: .weekCardTitle)
        )
    }

    /// "My week in Starhop:" and the App Store link.
    static var message: Text {
        Text(verbatim: String(localized: .weekCardMessage) + " " + storeLink.absoluteString)
    }

    /// What else the week holds, "5 tried · 8 new songs · 1 set", leaving out the parts that are zero; nil when
    /// they all are.
    func details(locale: Locale) -> String? {
        var parts: [LocalizedStringResource] = []
        if tried > 0 { parts.append(.weekCardTried(tried)) }
        if songs > 0 { parts.append(.weekCardSongs(songs)) }
        if sets > 0 { parts.append(.weekCardSets(sets)) }
        guard !parts.isEmpty else { return nil }
        return parts.map { part in
            var part = part
            part.locale = locale
            return String(localized: part)
        }
        .joined(separator: " · ")
    }
}
