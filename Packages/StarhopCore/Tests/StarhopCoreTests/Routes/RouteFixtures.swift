import Foundation
@testable import StarhopCore

/// Small libraries for the route tests.
enum RouteFixtures {
    static let date = Date(timeIntervalSince1970: 0)

    static func song(
        _ id: String, key: String? = nil, bpm: Double? = nil, energy: Int? = nil, deleted: Bool = false
    ) -> Song {
        Song(
            id: id,
            title: id,
            artist: "Artist",
            bpm: bpm.map { ResolvedValue(value: $0, source: .djay, confidence: 1, date: date) },
            key: key.flatMap(Camelot.parseKey).map { ResolvedValue(value: $0, source: .djay, confidence: 1, date: date) },
            energy: energy.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.5, date: date) },
            addedAt: date,
            deletedAt: deleted ? date : nil
        )
    }

    static func link(
        _ from: String, _ to: String, flames: Int = 3, status: TransitionStatus = .tested, kind: TransitionKind = .transition
    ) -> Transition {
        Transition(from: from, to: to, kind: kind, rating: Rating(flames), status: status, createdAt: date)
    }

    /// Every one of the 24 keys twice, 124 BPM and energy 5, so only the keys tell songs apart.
    static func wheel() -> [Song] {
        var songs: [Song] = []
        for letter in ["A", "B"] {
            for number in 1...12 {
                for copy in ["x", "y"] {
                    songs.append(song("\(number)\(letter)-\(copy)", key: "\(number)\(letter)", bpm: 124, energy: 5))
                }
            }
        }
        return songs
    }

    /// Two ends that mix (8A at 124, 9A at 126) and `middles` songs around them in key, tempo and energy:
    /// a library with a lot of good choices.
    static func choices(middles: Int = 30) -> [Song] {
        let keys = ["8A", "9A", "7A", "8B", "9B", "10A", "6A"]
        var songs = [song("start", key: "8A", bpm: 124, energy: 5), song("end", key: "9A", bpm: 126, energy: 6)]
        for i in 0..<middles {
            songs.append(song("mid-\(i)", key: keys[i % keys.count], bpm: 122 + Double(i % 7), energy: 4 + i % 4))
        }
        return songs
    }

    /// A library the way a house DJ's looks: every key, 118 to 132 BPM, energy 3 to 9, a few songs missing a
    /// value, and `links` saved transitions.
    static func house(count: Int, links: Int, seed: UInt64) -> (songs: [Song], transitions: [Transition]) {
        var state = seed
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        let songs = (0..<count).map { i in
            let key: String? = next(25) == 0 ? nil : "\(next(12) + 1)\(next(2) == 0 ? "A" : "B")"
            let bpm: Double? = next(25) == 0 ? nil : 118 + Double(next(15))
            let energy: Int? = next(20) == 0 ? nil : 3 + next(7)
            return song("s\(i)", key: key, bpm: bpm, energy: energy)
        }
        var transitions: [Transition] = []
        for _ in 0..<links {
            let a = next(count), b = next(count)
            if a != b {
                transitions.append(link("s\(a)", "s\(b)", flames: next(6), status: [.idea, .tested, .played][next(3)]))
            }
        }
        return (songs, transitions)
    }

    /// A library of `count` songs with spread-out keys, tempos and energies, and some saved transitions.
    static func random(count: Int, links: Int, seed: UInt64) -> (songs: [Song], transitions: [Transition]) {
        var state = seed
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        let songs = (0..<count).map { i in
            let key: String? = next(12) == 0 ? nil : "\(next(12) + 1)\(next(2) == 0 ? "A" : "B")"
            let bpm: Double? = next(15) == 0 ? nil : 100 + Double(next(50))
            let energy: Int? = next(10) == 0 ? nil : 1 + next(10)
            return song("s\(i)", key: key, bpm: bpm, energy: energy)
        }
        var transitions: [Transition] = []
        for _ in 0..<links {
            let a = next(count), b = next(count)
            if a != b {
                transitions.append(link("s\(a)", "s\(b)", flames: next(6), status: [.idea, .tested, .played][next(3)]))
            }
        }
        return (songs, transitions)
    }
}

extension Route {
    /// The key relation kinds along the route, hop by hop.
    var keyKinds: [KeyRelation.Kind] {
        hops.compactMap { hop in
            for reason in hop.reasons {
                if case .key(let relation) = reason { return relation.kind }
            }
            return nil
        }
    }

    /// Whether each hop is a saved transition.
    var saved: [Bool] {
        hops.map { hop in
            hop.reasons.contains { if case .savedTransition = $0 { true } else { false } }
        }
    }
}
