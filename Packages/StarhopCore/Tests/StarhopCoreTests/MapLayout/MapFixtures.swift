import Foundation
@testable import StarhopCore

/// Libraries shaped like Nick's for the map's tests. Song IDs are made up; the titles are the songs in his
/// notes, so a failing test reads like the map it describes.
enum MapFixtures {
    static func link(
        _ from: String, _ to: String, kind: TransitionKind = .transition, rating: Int = 0,
        status: TransitionStatus = .idea, createdAt: Double = 0
    ) -> Transition {
        Transition(from: from, to: to, kind: kind, rating: Rating(rating), status: status,
                   createdAt: Date(timeIntervalSince1970: createdAt))
    }

    /// Nick's fourteen transitions: brand new chanel$ > Wasted (tested, 3 flames) > Ritual (an idea) >
    /// Saving Up (tested, 5), a run of three ideas, three mashups, and pairs.
    static let nickLinks: [Transition] = [
        link("chanel", "wasted", rating: 3, status: .tested, createdAt: 1),
        link("wasted", "ritual", createdAt: 2),
        link("ritual", "saving", rating: 5, status: .tested, createdAt: 3),
        link("sayname", "getlucky", kind: .mashup, createdAt: 4),
        link("sanfran", "3am", createdAt: 5),
        link("3am", "messy", createdAt: 6),
        link("messy", "judas", createdAt: 7),
        link("tank", "batman", createdAt: 8),
        link("danza2014", "kuduro", kind: .mashup, createdAt: 9),
        link("kuduro", "openhearts", createdAt: 10),
        link("whatthehell", "language", kind: .mashup, createdAt: 11),
        link("kokain", "prettyfly", createdAt: 12),
        link("inyoureyes", "january", createdAt: 13),
        link("wayside", "dummo", createdAt: 14),
    ]

    static let nickTitles: [String: String] = [
        "chanel": "brand new chanel$", "wasted": "Wasted", "ritual": "Ritual", "saving": "Saving Up",
        "sayname": "Say My Name", "getlucky": "Get Lucky", "sanfran": "San Frandisco", "3am": "3am",
        "messy": "Messy", "judas": "Judas", "tank": "Tank!", "batman": "Batman Theme", "danza2014": "Danza 2014",
        "kuduro": "Danza Kuduro", "openhearts": "Open Hearts", "whatthehell": "What the Hell",
        "language": "Language", "kokain": "Kein Kokain", "prettyfly": "Pretty Fly (For a White Guy)",
        "inyoureyes": "In Your Eyes", "january": "January", "wayside": "Wayside", "dummo": "Dummo Loop",
    ]

    static let nickGraph = TransitionGraph(nickLinks)

    static func nickTree(_ focus: String, show: MapTree.Show = .both, claim: String? = nil) -> MapTree {
        MapTree(graph: nickGraph, focusID: focus, show: show, titles: nickTitles, claim: claim)
    }

    /// A busy focus: `after` songs after it and `before` songs into it, each with `fanout` songs one step
    /// further. Ratings and statuses vary so sorting has work to do.
    static func busy(after: Int, before: Int, fanout: Int) -> (graph: TransitionGraph, titles: [String: String]) {
        var links: [Transition] = []
        var titles: [String: String] = ["f": "Focus"]
        var n = 0.0
        let statuses: [TransitionStatus] = [.idea, .tested, .played, .heard]
        for i in 0..<after {
            let id = "a\(i)"
            titles[id] = "After \(i)"
            n += 1
            links.append(link("f", id, rating: i % 4, status: statuses[i % 4], createdAt: n))
            for j in 0..<fanout {
                let child = "a\(i)-\(j)"
                titles[child] = "After \(i).\(j)"
                n += 1
                links.append(link(id, child, rating: j % 3, status: statuses[(i + j) % 4], createdAt: n))
            }
        }
        for i in 0..<before {
            let id = "b\(i)"
            titles[id] = "Before \(i)"
            n += 1
            links.append(link(id, "f", rating: (i + 1) % 4, status: statuses[(i + 2) % 4], createdAt: n))
            for j in 0..<fanout {
                let parent = "b\(i)-\(j)"
                titles[parent] = "Before \(i).\(j)"
                n += 1
                links.append(link(parent, id, rating: j % 3, status: statuses[(i + j + 1) % 4], createdAt: n))
            }
        }
        return (TransitionGraph(links), titles)
    }

    /// A deep, busy focus: every song has `fanout` songs after it (and, on the before side, into it), down
    /// to `depth` steps, each its own song, so each side is a full tree. Ratings, stars and statuses vary.
    static func deep(fanout: Int, depth: Int) -> (graph: TransitionGraph, titles: [String: String]) {
        var links: [Transition] = []
        var titles: [String: String] = ["f": "Focus"]
        var n = 0.0
        let statuses: [TransitionStatus] = [.idea, .tested, .played, .heard]
        func grow(_ parent: String, prefix: String, level: Int, after: Bool) {
            guard level <= depth else { return }
            for i in 0..<fanout {
                let id = "\(prefix)\(i)"
                titles[id] = (after ? "After " : "Before ") + id.dropFirst()
                n += 1
                let rating = (i + level) % 4, status = statuses[(i * 3 + level) % 4]
                let made = after
                    ? link(parent, id, rating: rating, status: status, createdAt: n)
                    : link(id, parent, rating: rating, status: status, createdAt: n)
                var starred = made
                starred.starred = i == fanout - 1
                links.append(starred)
                grow(id, prefix: id + ".", level: level + 1, after: after)
            }
        }
        grow("f", prefix: "a", level: 1, after: true)
        grow("f", prefix: "b", level: 1, after: false)
        return (TransitionGraph(links), titles)
    }

    /// A seeded random library for the overlap sweep: a deterministic generator, so a failure repeats.
    static func random(seed: UInt64, songs: Int, links count: Int) -> TransitionGraph {
        var rng = SplitMix64(seed: seed)
        var links: [Transition] = []
        var ids: Set<String> = []
        for i in 0..<count {
            let a = Int(rng.next() % UInt64(songs)), b = Int(rng.next() % UInt64(songs))
            guard a != b else { continue }
            let kind: TransitionKind = rng.next() % 7 == 0 ? .mashup : .transition
            let status = TransitionStatus.allCases[Int(rng.next() % 4)]
            let made = link("s\(a)", "s\(b)", kind: kind, rating: Int(rng.next() % 6), status: status, createdAt: Double(i))
            // A real library stores one row per transition ID.
            if ids.insert(made.id).inserted { links.append(made) }
        }
        return TransitionGraph(links)
    }
}

/// SplitMix64: a tiny, fixed pseudo-random generator for reproducible fixtures.
struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
