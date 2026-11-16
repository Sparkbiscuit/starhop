#if DEBUG
import Foundation
import StarhopCore

/// Made-up songs for SwiftUI previews. Never real library data.
enum PreviewSamples {
    static let keys: [MusicalKey] = [
        MusicalKey(tonic: 9, mode: .minor), // 8A
        MusicalKey(tonic: 0, mode: .major), // 8B
        MusicalKey(tonic: 4, mode: .minor), // 9A
        MusicalKey(tonic: 7, mode: .major), // 9B
        MusicalKey(tonic: 2, mode: .minor), // 7A
        MusicalKey(tonic: 6, mode: .major), // 2B
        MusicalKey(tonic: 1, mode: .minor), // 12A
    ]

    static let songs: [Song] = [
        song("am:9001", "Midnight Ferry (feat. Ada Vale)", "Lumen Harbor", key: keys[0], bpm: 124, energy: 6),
        song("am:9002", "Paper Lanterns", "Northbound", key: keys[2], bpm: 126, energy: 7),
        song("am:9003", "Glasshouse", "Wren & Mica", key: keys[3], bpm: 128.5, energy: 8),
        song("am:9004", "Slow Orbit (with Kite)", "Sable", key: keys[5], bpm: 98, energy: 4),
    ]

    static let noPreview = Song(id: "local:sample", title: "Untitled Edit", artist: "Unknown", addedAt: date)

    private static let date = Date(timeIntervalSince1970: 1_794_774_120)

    private static func song(_ id: String, _ title: String, _ artist: String, key: MusicalKey, bpm: Double, energy: Int) -> Song {
        Song(
            id: id, title: title, artist: artist,
            appleMusicId: SongID.value(of: id),
            previewURL: "https://example.com/\(id).m4a",
            url: "https://music.apple.com/song/\(SongID.value(of: id) ?? "")",
            bpm: ResolvedValue(value: bpm, source: .previewEstimate, confidence: 0.8, date: date),
            key: ResolvedValue(value: key, source: .previewEstimate, confidence: 0.6, date: date),
            energy: ResolvedValue(value: energy, source: .previewEstimate, confidence: 0.5, date: date),
            addedAt: date
        )
    }
}
#endif
