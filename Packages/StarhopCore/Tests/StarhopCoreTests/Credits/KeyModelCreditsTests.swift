import Foundation
import Testing
@testable import StarhopCore

/// The key model's credits (About, Acknowledgements): CC BY asks for each song's creator, title and licence, so the
/// list has to be whole, and has to follow the files the model was trained from.
@Suite("Key model credits")
struct KeyModelCreditsTests {
    static let data = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Tools/analysis-eval/data/fma-keys")
    static let hasData = FileManager.default.fileExists(atPath: data.appending(path: "labels.json").path)
        && FileManager.default.fileExists(atPath: data.appending(path: "attribution.json").path)

    @Test("Every song has its creator, title, licence and page")
    func complete() {
        let tracks = KeyModelCredits.tracks
        #expect(!tracks.isEmpty)
        for track in tracks {
            #expect(!track.artist.isEmpty && !track.title.isEmpty, "\(track.id)")
            #expect(track.licenceKind != nil, "\(track.id): \(track.licence)")
            #expect(track.url.hasPrefix("https://freemusicarchive.org/"), "\(track.id): \(track.url)")
        }
        #expect(Set(tracks.map(\.id)).count == tracks.count, "no song twice")
    }

    @Test("Each licence names itself and links to where it's written")
    func licences() {
        for licence in KeyModelCredits.Licence.allCases {
            #expect(!licence.name.isEmpty)
            #expect(licence.url.scheme == "https" && licence.url.host == "creativecommons.org", "\(licence)")
        }
        // Every licence the list uses is one the screen can show.
        #expect(Set(KeyModelCredits.tracks.map(\.licence)).isSubset(of: Set(KeyModelCredits.Licence.allCases.map(\.rawValue))))
    }

    /// The model card says 294 songs: the train split's songs with a confirmed key, and nobody else. A change to
    /// either data file needs Tools/analysis-train/credits.py run again.
    @Test("It's the songs the model was trained on, no more and no fewer", .enabled(if: hasData))
    func followsTheTrainingData() throws {
        struct Labels: Decodable {
            struct Track: Decodable { let id: String; let split: String; let keyConfirmed: Bool? }
            let tracks: [Track]
        }
        struct Attribution: Decodable {
            struct Track: Decodable { let id: String; let artist: String; let title: String; let licenceURL: String }
            let tracks: [Track]
        }
        let labels = try JSONDecoder().decode(Labels.self, from: Data(contentsOf: Self.data.appending(path: "labels.json")))
        let attribution = try JSONDecoder().decode(Attribution.self, from: Data(contentsOf: Self.data.appending(path: "attribution.json")))
        let trained = Set(labels.tracks.filter { $0.split == "train" && $0.keyConfirmed == true }.map(\.id))
        #expect(Set(KeyModelCredits.tracks.map(\.id)) == trained)
        #expect(KeyModelCredits.tracks.count == 294)
        let byID = Dictionary(uniqueKeysWithValues: attribution.tracks.map { ($0.id, $0) })
        for track in KeyModelCredits.tracks {
            let source = try #require(byID[track.id])
            #expect(source.artist.trimmingCharacters(in: .whitespaces) == track.artist, "\(track.id)")
            #expect(source.title.trimmingCharacters(in: .whitespaces) == track.title, "\(track.id)")
        }
    }
}
