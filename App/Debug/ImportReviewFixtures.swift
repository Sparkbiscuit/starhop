#if DEBUG
import Foundation
import StarhopCore
import StarhopSources

/// What `-StarhopFileReview rekordbox|csv|files|longest` opens: a file's review on a small made-up file, read
/// by the real readers (the music files are made by hand, since no audio ships in the app). `longest` is music
/// files named for the library's songs with the longest titles and artists, for the review at large text
/// sizes. Debug builds only.
enum ImportReviewFixtures {
    @MainActor
    static func review(_ kind: String, songs: [Song] = []) -> FileImportModel? {
        let date = Date()
        switch kind.lowercased() {
        case "longest":
            let batch = longest(from: songs, at: date)
            guard !batch.tracks.isEmpty else { return nil }
            return FileImportModel(batch: batch, fileName: String(localized: .fileImportFileCount(batch.tracks.count)))
        case "rekordbox":
            guard let batch = try? RekordboxXMLReader().read(Data(rekordbox.utf8)).batch(at: date) else { return nil }
            return FileImportModel(batch: batch, fileName: "rekordbox.xml")
        case "csv":
            guard let batch = try? PlaylistCSV.read(Data(exportify.utf8), name: "Friday Warmup", at: date) else { return nil }
            return FileImportModel(batch: batch, fileName: "Friday Warmup.csv")
        case "files":
            return FileImportModel(batch: files(at: date), fileName: String(localized: .fileImportFileCount(3)))
        default:
            return nil
        }
    }

    static let rekordbox = """
    <?xml version="1.0" encoding="UTF-8"?>
    <DJ_PLAYLISTS Version="1.0.0">
      <PRODUCT Name="rekordbox" Version="6.8.5" Company="AlphaTheta"/>
      <COLLECTION Entries="6">
        <TRACK TrackID="1" Name="Ritual" Artist="Tiësto, Jonas Blue, Rita Ora" TotalTime="198" AverageBpm="125.00" Tonality="8A"
               Location="file://localhost/Music/Ritual.mp3">
          <POSITION_MARK Name="" Type="0" Start="0.1" Num="-1"/>
          <POSITION_MARK Name="" Type="0" Start="170.2" Num="-1"/>
        </TRACK>
        <TRACK TrackID="2" Name="Saving Up" Artist="Dom Dolla" TotalTime="203" AverageBpm="125.00" Tonality="10A"
               Location="file://localhost/Music/Saving%20Up.mp3"/>
        <TRACK TrackID="3" Name="Losing It" Artist="FISHER" TotalTime="245" AverageBpm="125.00" Tonality="5A"
               Location="file://localhost/Music/Losing%20It.mp3"/>
        <TRACK TrackID="4" Name="Cola" Artist="CamelPhat, Elderbrook" TotalTime="226" AverageBpm="122.00" Tonality="Fm"
               Location="file://localhost/Music/Cola.mp3"/>
        <TRACK TrackID="5" Name="Rumble" Artist="Skrillex, Fred again.., Flowdan" TotalTime="236" AverageBpm="140.00" Tonality="11A"
               Location="file://localhost/Music/Rumble.mp3"/>
        <TRACK TrackID="6" Name="Miracle" Artist="Calvin Harris, Ellie Goulding" TotalTime="210" AverageBpm="143.00" Tonality="4A"
               Location="file://localhost/Music/Miracle.mp3"/>
      </COLLECTION>
      <PLAYLISTS>
        <NODE Type="0" Name="ROOT" Count="3">
          <NODE Name="Friday Peak" Type="1" KeyType="0" Entries="4">
            <TRACK Key="1"/><TRACK Key="2"/><TRACK Key="3"/><TRACK Key="4"/>
          </NODE>
          <NODE Name="Warmup Crate" Type="1" KeyType="0" Entries="2">
            <TRACK Key="4"/><TRACK Key="6"/>
          </NODE>
          <NODE Type="0" Name="HISTORY" Count="2">
            <NODE Name="HISTORY 2026-11-06" Type="1" KeyType="0" Entries="4">
              <TRACK Key="1"/><TRACK Key="2"/><TRACK Key="3"/><TRACK Key="5"/>
            </NODE>
            <NODE Name="HISTORY 2026-11-13" Type="1" KeyType="0" Entries="3">
              <TRACK Key="6"/><TRACK Key="1"/><TRACK Key="2"/>
            </NODE>
          </NODE>
        </NODE>
      </PLAYLISTS>
    </DJ_PLAYLISTS>
    """

    static let exportify = """
    "Track URI","Track Name","Album Name","Artist Name(s)","Duration (ms)"
    "spotify:track:0000000000000000000001","Ritual","Ritual","Tiësto,Jonas Blue,Rita Ora","198000"
    "spotify:track:0000000000000000000002","Saving Up","Saving Up","Dom Dolla","203000"
    "spotify:track:0000000000000000000003","Losing It","Losing It","FISHER","245000"
    "spotify:track:0000000000000000000004","Cola","Cola","CamelPhat,Elderbrook","226000"
    "spotify:track:0000000000000000000005","A Song Nobody Has","Demo","Not A Real Artist","180000"
    """

    /// Music files for the three songs with the longest artists and the three with the longest titles, taken
    /// in turn, the longest artists first (the first rows are what a shot at the largest text sizes shows).
    static func longest(from songs: [Song], at date: Date) -> ImportBatch {
        let byTitle = Array(songs.sorted { $0.title.count > $1.title.count }.prefix(3))
        let byArtist = Array(songs.sorted { $0.artist.count > $1.artist.count }.prefix(3))
        var picked: [Song] = []
        for song in zip(byArtist, byTitle).flatMap({ [$0, $1] }) where !picked.contains(where: { $0.id == song.id }) {
            picked.append(song)
        }
        let tracks = picked.enumerated().map { index, song in
            let id = "l\(index)"
            return ImportedTrack(
                id: id, title: song.title, artist: song.artist, durationMs: 200_000, durationSource: .file,
                bpm: song.effectiveBPM.map { ResolvedValue(value: $0, source: .fileTags, confidence: 1, date: date) },
                key: song.effectiveKey.map { ResolvedValue(value: $0, source: .fileTags, confidence: 1, date: date) },
                refs: SongRefs(fileFingerprint: "200000-" + id), fallbackSongID: SongID.file(fingerprint: "200000-" + id)
            )
        }
        return ImportBatch(source: .audioFiles, tracks: tracks)
    }

    static func files(at date: Date) -> ImportBatch {
        func track(_ id: String, _ title: String, _ artist: String, bpm: Double, key: String, source: ValueSource) -> ImportedTrack {
            ImportedTrack(
                id: id, title: title, artist: artist, durationMs: 200_000, durationSource: .file,
                bpm: ResolvedValue(value: bpm, source: source, confidence: 1, date: date),
                key: Camelot.parseKey(key).map { ResolvedValue(value: $0, source: source, confidence: 1, date: date) },
                refs: SongRefs(fileFingerprint: "200000-" + id), fallbackSongID: SongID.file(fingerprint: "200000-" + id)
            )
        }
        return ImportBatch(source: .audioFiles, tracks: [
            track("f0", "Rumble", "Skrillex, Fred again.., Flowdan", bpm: 140, key: "11A", source: .mixedInKey),
            track("f1", "Miracle", "Calvin Harris, Ellie Goulding", bpm: 143, key: "4A", source: .fileTags),
            track("f2", "Losing It (Studio Edit)", "FISHER", bpm: 125, key: "5A", source: .serato),
        ])
    }
}
#endif
