import StarhopCore
import SwiftUI

/// A song row's trailing facts, the same on every screen (desk 2026-11-17-whole-app, item 5): the key badge,
/// 8pt, then the BPM in a 44pt right-aligned column, whole, `.body` with aligned digits, in `ink1`. The
/// Library, Jot, Find a Path, the set page, the Song page's links and the pickers all use it, so the key and
/// BPM sit in the same place wherever a song is listed.
struct SongRowFacts: View {
    let key: MusicalKey?
    let bpm: Double?
    /// The song's ID, so an empty key badge can show its key being found.
    var songID: String?

    init(song: Song) {
        key = song.effectiveKey
        bpm = song.effectiveBPM
        songID = song.id
    }

    /// A row for something that isn't a song yet: an imported file's own key and BPM.
    init(key: MusicalKey?, bpm: Double?) {
        self.key = key
        self.bpm = bpm
    }

    @ScaledMetric(relativeTo: .body) private var bpmColumn: CGFloat = 44

    var body: some View {
        HStack(spacing: 8) {
            KeyBadge(key, songID: songID)
            BPMText(bpm, style: .row)
                .frame(minWidth: bpmColumn, alignment: .trailing)
        }
    }
}

/// The same facts as a line of words under a row's names (docs/design/whole-names.md, the gate): the key code at
/// its own width from the names' leading edge, then the BPM, with no columns kept. A row's rating follows it there.
struct SongFactsLine: View {
    let song: Song

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            KeyBadge(song.effectiveKey, songID: song.id, inLine: true)
            BPMText(song.effectiveBPM, style: .row)
        }
    }
}
