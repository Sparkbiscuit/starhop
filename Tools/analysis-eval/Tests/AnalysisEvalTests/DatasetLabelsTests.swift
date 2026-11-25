import AnalysisEval
import CryptoKit
import Foundation
import Testing

/// The public sets' labels and splits (docs/plans/analyzer.md, step 4a). Their splits were fixed by a hash
/// before any run; these tests recompute the hash, so a hand edit that moves a song, or a train track that
/// breaks the licence rule (data/LICENCES.md), fails here rather than quietly.
@Suite("analysis-eval: giantsteps and fma-keys labels")
struct DatasetLabelsTests {
    /// The script's `bucket`: the first eight bytes of sha256("<salt>/<key>"), big-endian, mod `modulus`.
    static func bucket(_ salt: String, _ key: String, _ modulus: UInt64) -> UInt64 {
        let digest = SHA256.hash(data: Data("\(salt)/\(key)".utf8))
        let value = digest.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return value % modulus
    }

    /// The label file's own JSON, for the fields `Label` doesn't carry (`licenceCode`).
    static func rawTracks(_ set: String) throws -> [[String: Any]] {
        let url = EvalPaths.data.appending(path: "\(set)/labels.json")
        let object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return try #require(object["tracks"] as? [[String: Any]])
    }

    @Test("giantsteps: evaluation only, whole-file kind, no train split, every clip dance")
    func giantstepsShape() throws {
        let labels = try LabelSet.load("giantsteps")
        #expect(labels.kind == .file)
        #expect(labels.tracks.allSatisfy { $0.split == Split.tuning || $0.split == Split.heldout }, "giantsteps is never trained on")
        #expect(labels.tracks.allSatisfy { $0.genre == "dance" })
        #expect(labels.tracks.allSatisfy { $0.bpm != nil || $0.key != nil })
        #expect(labels.about.contains("CC BY-SA 4.0") && labels.about.contains("never trained on"))
    }

    @Test("giantsteps: a clip is held out exactly when sha256 of giantsteps-v1/<id> mod 6 is 0")
    func giantstepsSplitRule() throws {
        let labels = try LabelSet.load("giantsteps")
        for track in labels.tracks {
            let heldOut = Self.bucket("giantsteps-v1", track.id, 6) == 0
            #expect((track.split == Split.heldout) == heldOut, "\(track.id): split \(track.split)")
        }
        let held = labels.tracks.filter { $0.split == Split.heldout }.count
        #expect(held > labels.tracks.count / 8 && held < labels.tracks.count / 4, "about one in six held out: \(held) of \(labels.tracks.count)")
    }

    @Test("giantsteps: counts of keys, confirmed keys and tempos")
    func giantstepsCounts() throws {
        let labels = try LabelSet.load("giantsteps")
        #expect(labels.tracks.count == 1186)
        #expect(labels.tracks.filter { $0.key != nil }.count == 567)
        #expect(labels.tracks.filter(\.hasConfirmedKey).count == 445)
        #expect(labels.tracks.filter { $0.bpm != nil }.count == 661)
        #expect(labels.tracks.filter { $0.bpm != nil && $0.key != nil }.count == 42)
    }

    @Test("fma-keys: train, tuning and held-out, whole-file kind")
    func fmaShape() throws {
        let labels = try LabelSet.load("fma-keys")
        #expect(labels.kind == .file)
        let counts = Dictionary(grouping: labels.tracks, by: \.split).mapValues(\.count)
        #expect(counts == [Split.train: 305, Split.tuning: 83, Split.heldout: 73])
        #expect(labels.tracks.allSatisfy { $0.key != nil && $0.bpm == nil }, "FMAK labels keys only")
    }

    @Test("fma-keys: the licence rule holds. Train is CC BY, CC0 or public domain; BY-SA is evaluation only")
    func fmaLicenceRule() throws {
        let raw = try Self.rawTracks("fma-keys")
        #expect(raw.count == 461)
        for track in raw {
            let id = track["id"] as? String ?? "?"
            let code = track["licenceCode"] as? String ?? "none"
            let split = track["split"] as? String ?? "?"
            #expect(["by", "zero", "mark", "by-sa"].contains(code), "\(id): licence \(code) isn't one we may use at all")
            if split == Split.train {
                #expect(["by", "zero", "mark"].contains(code), "\(id): a \(code) track must not train the shipped model")
            }
        }
    }

    @Test("fma-keys: no artist is in two splits, and an evaluation artist has at most 12 tracks")
    func fmaArtistsAreDisjoint() throws {
        let labels = try LabelSet.load("fma-keys")
        var splitsOf: [String: Set<String>] = [:]
        for track in labels.tracks { splitsOf[track.artist, default: []].insert(track.split) }
        #expect(splitsOf.values.allSatisfy { $0.count == 1 }, "artists in two splits: \(splitsOf.filter { $0.value.count > 1 }.keys.sorted())")
        let evaluation = Dictionary(grouping: labels.tracks.filter { $0.split != Split.train }, by: \.artist)
        #expect(evaluation.values.allSatisfy { $0.count <= 12 })
    }

    @Test("fma-keys: attribution.json names every train track, and only those")
    func fmaAttribution() throws {
        let labels = try LabelSet.load("fma-keys")
        let url = EvalPaths.data.appending(path: "fma-keys/attribution.json")
        let object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let tracks = try #require(object["tracks"] as? [[String: Any]])
        let named = Set(tracks.compactMap { $0["id"] as? String })
        #expect(named == Set(labels.tracks.filter { $0.split == Split.train }.map(\.id)))
        for track in tracks {
            let id = track["id"] as? String ?? "?"
            #expect((track["artist"] as? String)?.isEmpty == false && (track["title"] as? String)?.isEmpty == false, "\(id): artist and title")
            #expect((track["licenceURL"] as? String)?.hasPrefix("http") == true, "\(id): a licence link")
            #expect((track["url"] as? String)?.hasPrefix("http") == true, "\(id): a link to the track or its artist")
        }
    }

    @Test("A train split is a valid split")
    func trainIsValid() {
        let labels = LabelSet(set: "t", kind: .file, about: "", tracks: [
            Label(id: "a", artist: "A", title: "a", genre: "pop", split: "train", key: "C major"),
            Label(id: "b", artist: "B", title: "b", genre: "pop", split: "tuning", key: "C major"),
            Label(id: "c", artist: "C", title: "c", genre: "pop", split: "heldout", key: "A minor"),
        ])
        #expect(throws: Never.self) { try labels.validate() }
        #expect(Split.all.contains(Split.train))
    }
}
