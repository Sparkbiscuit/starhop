import Foundation
@testable import StarhopCore

/// A made-up library the size of a big DJ crate, the same every run: titles with featured credits in
/// brackets, accents and numbers, a few hundred artists, most songs with a key, a tempo and an Apple Music
/// ID, added over two years. For the timing harness and the tests that check a faster path against the
/// plain one.
enum LargeLibrary {
    private struct Random: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private static let words = [
        "Lantern", "Harbor", "Keeping", "Up", "Night", "Love", "Heart", "Fire", "Gold", "Summer", "Dance", "Light",
        "Dream", "Club", "Bass", "Drop", "Higher", "Feel", "Alive", "Forever", "Tonight", "Zürich", "Łódź",
        "Señorita", "Café", "Ölfeld", "Straße", "Mädchen", "Rhythm", "Body", "Move", "Sky", "Stars", "Ocean",
        "Wild", "Free", "Run", "Back", "Home", "Lost", "Found", "City", "Lights", "Sunset", "Morning", "2014",
        "99", "One", "Two", "Kings", "Queens", "Électrique", "Daydream", "Mirage", "Echo", "Pulse", "Waves",
        "Hold", "On", "Let", "Go", "Turn", "Around", "Silver", "Glide", "Garden", "Prism", "Meadow", "Comet",
    ]
    private static let names = [
        "Zoë", "Avicii", "Fisher", "Peggy", "Gou", "Eric", "Prydz", "Martin", "Garrix", "Robin", "Schulz",
        "Felix", "Jaehn", "Kygo", "Alesso", "Calvin", "Harris", "Dua", "Lipa", "Bonobo", "Röyksopp", "Moby",
        "Disclosure", "Duke", "Dumont", "Chris", "Lake", "John", "Summit", "Meduza", "Purple", "Disco", "Machine",
        "Marcus", "Vale", "Zedd", "Bicep", "Kölsch", "Fred", "Again", "Sofi", "Tukker", "Ofenbach", "Lost",
        "Frequencies", "Topic", "Joel", "Corry", "Nora", "Van", "Elken", "Ayybo", "Sonny", "Fodera", "Anyma",
    ]

    private static let syllables = [
        "ka", "lo", "mi", "ren", "to", "sa", "vel", "dor", "ni", "ra", "zu", "mar", "te", "li", "on", "bri", "an",
        "cel", "da", "fen", "go", "har", "is", "jo", "kel", "lum", "mo", "nor", "pa", "qui", "ros", "sel", "tar",
        "ul", "va", "wen", "xi", "yor", "zan", "é",
    ]

    /// A made-up word of two or three syllables, so the library has as many different words as a real one.
    private static func madeUpWord(using rng: inout Random) -> String {
        let word = (0..<Int.random(in: 2...3, using: &rng)).map { _ in syllables.randomElement(using: &rng)! }.joined()
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// `count` songs, deterministic for a seed.
    static func songs(_ count: Int = 5_000, seed: UInt64 = 0x5747_4850) -> [Song] {
        var rng = Random(state: seed)
        let artists: [String] = (0..<max(1, count / 8)).map { n in
            let first = n % 2 == 0 ? names.randomElement(using: &rng)! : madeUpWord(using: &rng)
            let second = n % 4 == 1 ? names.randomElement(using: &rng)! : madeUpWord(using: &rng)
            return n % 3 == 0 ? first : "\(first) \(second)"
        }
        let epoch = Date(timeIntervalSince1970: 1_700_000_000)
        return (0..<count).map { n in
            let length = Int.random(in: 1...4, using: &rng)
            var title = (0..<length).map { _ in
                Bool.random(using: &rng) ? words.randomElement(using: &rng)! : madeUpWord(using: &rng)
            }.joined(separator: " ")
            switch Int.random(in: 0..<10, using: &rng) {
            case 0: title += " (feat. \(artists.randomElement(using: &rng)!))"
            case 1: title += " [with \(artists.randomElement(using: &rng)!)]"
            case 2: title += " (\(words.randomElement(using: &rng)!) Remix)"
            case 3: title += " - Extended Mix"
            default: break
            }
            let artist = Int.random(in: 0..<6, using: &rng) == 0
                ? "\(artists.randomElement(using: &rng)!) & \(artists.randomElement(using: &rng)!)"
                : artists.randomElement(using: &rng)!
            let added = epoch.addingTimeInterval(Double(Int.random(in: 0..<63_000_000, using: &rng)))
            let hasKey = Int.random(in: 0..<10, using: &rng) != 0
            let hasBPM = Int.random(in: 0..<10, using: &rng) != 0
            let key = MusicalKey(tonic: Int.random(in: 0..<12, using: &rng), mode: Bool.random(using: &rng) ? .major : .minor)
            let bpm = Double(Int.random(in: 880...1_400, using: &rng)) / 10
            let hasID = Int.random(in: 0..<5, using: &rng) != 0
            let appleMusicId = hasID ? String(1_000_000_000 + n) : nil
            return Song(
                id: appleMusicId.map { "am:\($0)" } ?? "local:\(n)",
                title: title,
                artist: artist,
                durationMs: Int.random(in: 150_000...420_000, using: &rng),
                appleMusicId: appleMusicId,
                genres: [["Dance", "House"], ["Pop"], ["Hip-Hop/Rap"], ["Electronic"]].randomElement(using: &rng)!,
                bpm: hasBPM ? ResolvedValue(value: bpm, source: .previewEstimate, confidence: 0.8, date: added) : nil,
                key: hasKey ? ResolvedValue(value: key, source: .previewEstimate, confidence: 0.7, date: added) : nil,
                energy: ResolvedValue(value: Int.random(in: 1...10, using: &rng), source: .previewEstimate, confidence: 0.6, date: added),
                addedAt: added
            )
        }
    }

    /// `count` transitions between those songs, most running forward as sets do.
    static func transitions(among songs: [Song], count: Int = 1_500, seed: UInt64 = 0x4C49_4E4B) -> [Transition] {
        var rng = Random(state: seed)
        let epoch = Date(timeIntervalSince1970: 1_700_000_000)
        var made: [Transition] = []
        var seen: Set<String> = []
        while made.count < count {
            let a = Int.random(in: 0..<songs.count, using: &rng)
            let b = min(songs.count - 1, a + Int.random(in: 1...40, using: &rng))
            guard a != b, seen.insert("\(a)>\(b)").inserted else { continue }
            made.append(Transition(
                from: songs[a].id, to: songs[b].id, kind: .transition, rating: Rating(Int.random(in: 0...5, using: &rng)),
                createdAt: epoch.addingTimeInterval(Double(made.count))
            ))
        }
        return made
    }
}
