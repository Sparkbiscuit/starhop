import StarhopCore
import SwiftUI

/// The words the map says, mostly to VoiceOver (docs/design/m0-screens.md, Haptics and accessibility).
/// Every piece comes from the string catalog; this only puts them together.
@MainActor
enum MapText {
    /// Rated, tested or played: its chips go neutral.
    static func isProven(_ transition: StarhopCore.Transition) -> Bool {
        transition.rating.value > 0 || transition.status == .tested || transition.status == .played
    }

    static func status(_ transition: StarhopCore.Transition) -> String {
        switch transition.status {
        case .idea: String(localized: .mapStatusIdea)
        case .heard: String(localized: .mapStatusHeard)
        case .tested: String(localized: .mapStatusTested)
        case .played: String(localized: .mapStatusPlayed)
        }
    }

    /// "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. Energy 6 of 10."
    static func focusLabel(_ song: Song, isPlaying: Bool) -> String {
        var parts = [
            song.display.title + ", " + song.display.artists,
            KeyName.accessibilityLabel(song.effectiveKey),
            BPMText.accessibilityLabel(song.effectiveBPM),
            EnergyMeter.accessibilityLabel(song.effectiveEnergy),
        ]
        if isPlaying { parts.append(String(localized: .mapPlaying)) }
        return sentences(parts)
    }

    /// A node card with its line's facts joined on: "Ritual, Tiësto. 2B, F sharp major. 115 BPM. After
    /// Wasted. Idea. Clash, up 2.7 percent."
    static func nodeLabel(
        _ card: MapLayout.Card, song: Song, parent: Song?, from: Song?, to: Song?, isPlaying: Bool
    ) -> String {
        var parts = [
            song.display.title + ", " + song.display.artists,
            KeyName.accessibilityLabel(song.effectiveKey),
            BPMText.accessibilityLabel(song.effectiveBPM),
        ]
        if let parent {
            let name = parent.display.title
            parts.append(card.side == .before
                ? String(localized: .mapSpokenBefore(name))
                : String(localized: .mapSpokenAfter(name)))
        }
        if let transition = card.edge?.transition {
            if transition.kind == .mashup { parts.append(String(localized: .mapStatusMashup)) }
            parts.append(status(transition))
            if transition.rating.value > 0 { parts.append(String(localized: .ratingSpoken(transition.rating.value))) }
            if let from, let to {
                let relation = RelationChips.accessibilityLabel(
                    key: Camelot.keyRelation(from.effectiveKey, to.effectiveKey),
                    tempo: Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
                )
                if !relation.isEmpty { parts.append(relation.prefix(1).uppercased() + relation.dropFirst()) }
            }
        }
        if isPlaying { parts.append(String(localized: .mapPlaying)) }
        return sentences(parts)
    }

    /// Joins facts as short sentences: "A. B. C."
    private static func sentences(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }

    // MARK: - Go to Song

    /// Songs for a Go to Song query, best first: a query that reads as a key ("8A", "Am") or a tempo puts
    /// that key's songs, or those within 3 BPM, first; then titles and artists that contain it, ignoring
    /// case and accents. An empty query matches nothing (the sheet shows Recent instead).
    static func search(_ songs: [Song], query: String) -> [Song] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var first: [Song] = []
        if q.count >= 2, let key = Camelot.parseKey(q) {
            first = songs.filter { $0.effectiveKey == key }
        } else if let bpm = Double(q.replacingOccurrences(of: ",", with: ".")), bpm > 0 {
            first = songs.filter { song in song.effectiveBPM.map { abs($0 - bpm) <= 3 } ?? false }
                .sorted { abs(($0.effectiveBPM ?? 0) - bpm) < abs(($1.effectiveBPM ?? 0) - bpm) }
        }
        let firstIDs = Set(first.map(\.id))
        let text = songs.filter { song in
            !firstIDs.contains(song.id)
                && (song.title.localizedStandardContains(q) || song.artist.localizedStandardContains(q))
        }
        return first + text
    }
}
