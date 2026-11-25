#if DEBUG
import Foundation
import StarhopAnalysis
import StarhopCore
import StarhopStore

/// Songs in each whole-file state, for shots and the gate (docs/design/analyzer-states.md, What the gate
/// checks), through the real `localFile` rows and the real queue. Debug builds only; see `DebugLaunch`.
///
/// `-StarhopDemoFiles states` adds one song per state (artist "Starhop Demo"; open one with
/// `-StarhopSong <title>`):
///
/// | # | State | Title | The tiles |
/// |---|---|---|---|
/// | 1 | Waiting | Night Bus Home | empty; queued behind Tidal Static, never read |
/// | 2 | Reading | Tidal Static | empty; in the queue, never finishing |
/// | 3 | Read from the whole file | Glass Elevator | all three from the file |
/// | 6 | Copy-protected | Velvet Receipt | preview estimates |
/// | 7 | Damaged | Broken Halo | preview estimates. Read Again reads a real file (a click track), and the line clears |
/// | 8 | Too long | Sunrise Set | preview estimates |
/// | 9 | No tempo | Ambient Shore | key and energy from the file, no BPM |
/// | 10 | Not found | Lost Harbour | djay's values. Its file is made and deleted, so Locate File… has a real bookmark to replace |
/// | 11 | In iCloud | Cloudbank | empty |
///
/// With `-StarhopFilesPaused lowPower` (or `hot`) the queue holds, so 1 and 2 both read as paused, and the
/// Library says why. `failed` adds the same songs less 1 and 2, so nothing is queued, the run is over, and
/// the Library's notice counts 6, 7, 8 and 10. `reading` adds twelve songs with nothing yet ("Crate Dig 1"
/// to "Crate Dig 12"): three are read in under a second each, nine never finish: "reading files, 3 of 12".
///
/// Each launch puts the songs and their files back in their states (after a Read Again, say), and queues the
/// queue's two (or nine) again.
@MainActor
enum DebugFileStates {
    enum Mode: String {
        case states, failed, reading
    }

    /// Files in these folders are the demo's: never finished (`hold`), or read at once with made-up values
    /// (`quick`). Neither exists on disk.
    nonisolated static let holdFolder = "starhop-demo-hold"
    nonisolated static let quickFolder = "starhop-demo-quick"
    static let artist = "Starhop Demo"

    /// The analyzer, with the demo's folders answered without it.
    nonisolated static func reading(_ real: @escaping FullTrackQueue.Read) -> FullTrackQueue.Read {
        { url, tempoRange in
            switch url.deletingLastPathComponent().lastPathComponent {
            case holdFolder:
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                }
                return .cancelled
            case quickFolder:
                try? await Task.sleep(for: .milliseconds(600))
                if Task.isCancelled { return .cancelled }
                let n = Double(url.deletingPathExtension().lastPathComponent.split(separator: " ").last.flatMap { Int($0) } ?? 1)
                let date = EpochMilliseconds.normalized(Date())
                let version = Analyzer.fullTrackVersions.current
                return .read(AnalyzerEstimates(
                    bpm: ResolvedValue(value: 120 + n, source: .fullTrackAnalysis, confidence: 0.8, date: date, analyzerVersion: version),
                    key: ResolvedValue(value: MusicalKey(tonic: Int(n) % 12, mode: .minor), source: .fullTrackAnalysis, confidence: 0.6, date: date, analyzerVersion: version),
                    energy: ResolvedValue(value: 6, source: .fullTrackAnalysis, confidence: 0, date: date, analyzerVersion: version)
                ))
            default:
                return await real(url, tempoRange)
            }
        }
    }

    /// `-StarhopFilesPaused lowPower|hot`: the queue holds as Low Power Mode or heat would make it.
    static func pause(_ conditions: inout FullTrackQueue.Conditions) {
        switch DebugFlags.string("StarhopFilesPaused")?.lowercased() {
        case "lowpower": conditions.isLowPower = true
        case "hot": conditions.isHot = true
        default: break
        }
    }

    /// One demo song and its file.
    private struct Demo {
        var title: String
        var slug: String
        /// The values the tiles show.
        var values: Values = .none
        /// The row's last reading, if any.
        var outcome: LocalFile.Outcome?
        var missing: LocalFile.Missing?
        /// Queued: never finishing.
        var queued = false
        /// A real file to bookmark: kept (Read Again reads it) or deleted (not found).
        var realFile: RealFile?

        enum Values {
            case none, estimates, wholeFile, keyAndEnergy, djay
        }

        enum RealFile {
            case kept, deleted
        }

        var fingerprint: String { "demo-file-\(slug)" }
        var songID: String { "debug-file-\(slug)" }
    }

    private static let states: [Demo] = [
        Demo(title: "Night Bus Home", slug: "waiting", queued: true),
        Demo(title: "Tidal Static", slug: "reading", queued: true),
        Demo(title: "Glass Elevator", slug: "read", values: .wholeFile, outcome: .read),
        Demo(title: "Velvet Receipt", slug: "protected", values: .estimates, outcome: .protected),
        Demo(title: "Broken Halo", slug: "damaged", values: .estimates, outcome: .damaged, realFile: .kept),
        Demo(title: "Sunrise Set", slug: "too-long", values: .estimates, outcome: .tooLong),
        Demo(title: "Ambient Shore", slug: "no-tempo", values: .keyAndEnergy, outcome: .noTempo),
        Demo(title: "Lost Harbour", slug: "not-found", values: .djay, outcome: .read, missing: .notFound, realFile: .deleted),
        Demo(title: "Cloudbank", slug: "in-cloud", missing: .inCloud),
    ]

    static func add(_ mode: Mode, library: LibraryModel, files: FullTrackQueue) async {
        guard let database = library.database else { return }
        let demos: [Demo] = switch mode {
        case .states: states
        case .failed: states.filter { !$0.queued }
        case .reading: (1...12).map { Demo(title: "Crate Dig \($0)", slug: "crate-\($0)", queued: true) }
        }
        let have = Set(library.songs.map(\.id))
        let fresh = demos.filter { !have.contains($0.songID) }
        let date = Date(timeIntervalSince1970: 1_763_500_000)
        let folder = URL.applicationSupportDirectory.appending(path: "Starhop/Demo Files", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Every launch, so a run after Read Again or Locate File starts from its state again.
        for demo in demos {
            try? database.songs.save(song(demo, at: date))
            guard demo.outcome != nil || demo.missing != nil else { continue }
            var bookmark: Data?
            if let real = demo.realFile {
                let url = folder.appending(path: "\(demo.title).wav", directoryHint: .notDirectory)
                try? writeClickTrack(to: url)
                // Said on stdout, so a run from Terminal shows whether this build can make the bookmark the
                // real path makes (an ad hoc Mac build has no bookmarks entitlement).
                let scoped = FileBookmarks.system.make(url)
                say("\(demo.title): bookmark \(scoped == nil ? "not made" : "made, \(scoped!.count) bytes")")
                bookmark = scoped ?? (try? url.bookmarkData())
                if real == .deleted { try? FileManager.default.removeItem(at: url) }
            }
            try? database.localFiles.save(LocalFile(
                fingerprint: demo.fingerprint, songID: demo.songID, bookmark: bookmark, displayName: "\(demo.title).wav",
                lastSeenAt: date, triedVersion: demo.outcome == nil ? nil : Analyzer.fullTrackVersions.current,
                outcome: demo.outcome, missing: demo.missing
            ))
        }
        await files.reloadFiles(from: database)
        // After the launch's look at the files (3 seconds on), what each demo song's state is, on stdout.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            for demo in demos {
                guard let song = library.song(demo.songID) else { continue }
                say("\(demo.title): \(files.fileState(for: song).map(\.rawValue) ?? "none")")
            }
        }
        // The queue's songs: made up each launch, at paths that don't exist.
        let queued = demos.filter(\.queued)
        if !queued.isEmpty {
            let tmp = URL.temporaryDirectory
            let jobs = queued.enumerated().map { index, demo in
                // `reading`: the first three are read at once, the rest never finish.
                let quick = mode == .reading && index < 3
                let url = tmp.appending(path: quick ? quickFolder : holdFolder, directoryHint: .isDirectory)
                    .appending(path: "\(demo.title).m4a", directoryHint: .notDirectory)
                return FullTrackQueue.Job(url: url, fingerprint: demo.fingerprint, songID: demo.songID)
            }
            files.enqueue(jobs, into: database)
        }
        for _ in 0..<50 where library.songs.count < have.count + fresh.count {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// A line on stderr, unbuffered, for a run from Terminal.
    private static func say(_ line: String) {
        FileHandle.standardError.write(Data("DebugFileStates: \(line)\n".utf8))
    }

    private static func song(_ demo: Demo, at date: Date) -> Song {
        var song = Song(id: demo.songID, title: demo.title, artist: artist, refs: SongRefs(fileFingerprint: demo.fingerprint), addedAt: date)
        let version = Analyzer.fullTrackVersions.current
        let key = MusicalKey(tonic: 7, mode: .minor)
        func value<V>(_ value: V, _ source: ValueSource) -> ResolvedValue<V> {
            let analyzer = source == .fullTrackAnalysis ? version : (source == .previewEstimate ? Analyzer.version : nil)
            return ResolvedValue(value: value, source: source, confidence: 0.7, date: date, analyzerVersion: analyzer)
        }
        switch demo.values {
        case .none:
            break
        case .estimates:
            song.bpm = value(122.0, .previewEstimate)
            song.key = value(key, .previewEstimate)
            song.energy = value(6, .previewEstimate)
        case .wholeFile:
            song.bpm = value(124.0, .fullTrackAnalysis)
            song.key = value(key, .fullTrackAnalysis)
            song.energy = value(7, .fullTrackAnalysis)
        case .keyAndEnergy:
            song.key = value(MusicalKey(tonic: 2, mode: .major), .fullTrackAnalysis)
            song.energy = value(3, .fullTrackAnalysis)
        case .djay:
            song.bpm = value(126.0, .djay)
            song.key = value(key, .djay)
            song.energy = value(8, .djay)
        }
        return song
    }

    /// Eight seconds of a kick on every beat at 120 BPM under an A minor chord: a real file the analyzer reads
    /// in a moment, so Read Again on the damaged demo song clears its line.
    private static func writeClickTrack(to url: URL) throws {
        let rate = 44_100, seconds = 8
        let beat = Double(rate) * 60 / 120
        var samples = [Int16](repeating: 0, count: rate * seconds)
        for i in samples.indices {
            let t = Double(i) / Double(rate)
            var v = 0.1 * (sin(2 * .pi * 220 * t) + sin(2 * .pi * 261.63 * t) + sin(2 * .pi * 329.63 * t)) / 3
            let sinceBeat = Double(i).truncatingRemainder(dividingBy: beat) / Double(rate)
            if sinceBeat < 0.12 { v += 0.7 * exp(-sinceBeat * 40) * sin(2 * .pi * 55 * sinceBeat) }
            samples[i] = Int16(max(-1, min(1, v)) * 32_000)
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8))
        append(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(rate))
        append(UInt32(rate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(bytes)
        for sample in samples { append(sample) }
        try data.write(to: url)
    }
}
#endif
