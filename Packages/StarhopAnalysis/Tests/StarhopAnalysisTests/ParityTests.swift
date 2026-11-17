import Foundation
import StarhopCore
import Testing
@testable import StarhopAnalysis

/// The port against the web analyzer and the ground truth, on real previews. Opt-in and local only: the
/// previews and the seed are gitignored and live in the main checkout, and the seed suite streams Apple
/// previews. Run it optimized:
///
///     node Tools/analysis-eval/web-reference.ts      # the web's numbers, into build/analysis-eval
///     STARHOP_PARITY=1 swift test -c release --filter Parity
///
/// Paths: STARHOP_EVAL_DIR (web/tools/analyzer-eval of the main checkout), STARHOP_WEB_REFERENCE
/// (build/analysis-eval/web-reference.json), STARHOP_SEED (the main checkout's enriched seed). Each suite
/// skips when its files aren't there. Reports print, and land in build/analysis-eval as JSON (numbers only).
@Suite("Parity with the web analyzer", .enabled(if: Parity.isEnabled), .serialized)
struct ParityTests {
    @Test("The evaluation previews: the web's BPM and key, and the ground truth", .enabled(if: Parity.hasEvalSet))
    func evaluationSet() throws {
        let truth = try Parity.groundTruth()
        let web = (try? Parity.webReference()) ?? [:]
        var rows: [[String: Any]] = []
        var bpmSame = 0, keySame = 0, energySame = 0, compared = 0
        var bpmOK = 0, bpmOctave = 0, keyExact = 0, keyConfirmed = 0, keyExactConfirmed = 0
        var decoderBPM = 0, decoderKey = 0, decoded = 0
        var report = ["song | truth | swift | web | m4a decode"]
        for track in truth {
            guard let clip = Parity.loadF32(track.trackId) else { continue }
            let a = Analyzer.analyze(channels: clip, sampleRate: 44100)
            let verdict = Parity.bpmVerdict(a.bpm, track.bpm)
            if verdict == "ok" { bpmOK += 1 }
            if verdict != "wrong" { bpmOctave += 1 }
            if a.key == track.key { keyExact += 1 }
            if !track.keyDisputed {
                keyConfirmed += 1
                if a.key == track.key { keyExactConfirmed += 1 }
            }
            var line = "\(track.artist) - \(track.title) | \(track.bpm) \(Parity.name(track.key)) | \(a.bpm) \(Parity.name(a.key)) E\(a.energy)/\(a.webEnergy)"
            if let w = web[track.trackId] {
                compared += 1
                if w.bpm == a.bpm { bpmSame += 1 }
                if w.key == a.key { keySame += 1 }
                if w.energy == a.webEnergy { energySame += 1 }
                line += " | \(w.bpm) \(Parity.name(w.key)) E\(w.energy)"
            }
            if let data = Parity.loadM4A(track.trackId), let audio = try? PreviewDecoder.decode(data) {
                let b = Analyzer.analyze(channels: audio.channels, sampleRate: audio.sampleRate)
                decoded += 1
                if b.bpm == a.bpm { decoderBPM += 1 }
                if b.key == a.key { decoderKey += 1 }
                line += " | \(b.bpm) \(Parity.name(b.key)) E\(b.energy)"
            }
            report.append(line)
            rows.append(Parity.row(track.trackId, title: track.title, artist: track.artist, a))
        }
        report.append("Against the web on the same decoded samples: BPM \(bpmSame)/\(compared), key \(keySame)/\(compared), web energy \(energySame)/\(compared)")
        report.append("Against the ground truth: BPM within 2% \(bpmOK)/\(rows.count), allowing double or half \(bpmOctave)/\(rows.count), key exact \(keyExact)/\(rows.count) (confirmed keys \(keyExactConfirmed)/\(keyConfirmed))")
        report.append("AudioToolbox decode of the .m4a against ffmpeg's: same BPM \(decoderBPM)/\(decoded), same key \(decoderKey)/\(decoded)")
        print(report.joined(separator: "\n"))
        try Parity.write(rows, to: "swift-eval.json")
        #expect(!rows.isEmpty)
        if compared > 0 {
            #expect(bpmSame == compared)
            #expect(keySame == compared)
        }
    }

    @Test("Nick's seed: streamed and decoded in memory, against the web's numbers", .enabled(if: Parity.hasSeed))
    func seed() async throws {
        let tracks = try Parity.seedTracks()
        var rows: [[String: Any]] = []
        var report = ["song | web bpm key E | swift bpm key E (web E)"]
        var bpmSame = 0, keySame = 0, compared = 0, failed: [String] = []
        for track in tracks {
            guard let data = await Parity.fetchPreview(track) else {
                failed.append(track.title)
                continue
            }
            let audio = try PreviewDecoder.decode(data)
            let a = Analyzer.analyze(channels: audio.channels, sampleRate: audio.sampleRate)
            var line = "\(track.title) - \(track.artist)"
            if let web = track.web {
                compared += 1
                if web.bpm == a.bpm { bpmSame += 1 }
                if web.key == a.key { keySame += 1 }
                line += " | \(web.bpm) \(Parity.name(web.key)) E\(web.energy)"
            }
            line += " | \(a.bpm) \(Parity.name(a.key)) E\(a.energy) (\(a.webEnergy))"
            report.append(line)
            var row = Parity.row(track.appleId ?? 0, title: track.title, artist: track.artist, a)
            row["oldEnergy"] = track.web?.energy
            rows.append(row)
        }
        report.append("Against the web's seed numbers: BPM \(bpmSame)/\(compared), key \(keySame)/\(compared); not fetched: \(failed)")
        print(report.joined(separator: "\n"))
        try Parity.write(rows, to: "swift-seed.json")
        #expect(!rows.isEmpty)
    }
}

/// Paths, loaders and scoring for the parity suites.
enum Parity {
    static let environment = ProcessInfo.processInfo.environment
    static let isEnabled = environment["STARHOP_PARITY"] == "1"
    static let evalDir = URL(fileURLWithPath: environment["STARHOP_EVAL_DIR"] ?? "/Users/nichris/Desktop/Starhop/web/tools/analyzer-eval")
    static let seedURL = URL(fileURLWithPath: environment["STARHOP_SEED"] ?? "/Users/nichris/Desktop/Starhop/DJ notes.enriched.segue.json")
    /// The repository: four folders up from this file.
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let outputDir = repo.appending(path: "build/analysis-eval", directoryHint: .isDirectory)
    static let webReferenceURL = URL(fileURLWithPath: environment["STARHOP_WEB_REFERENCE"] ?? outputDir.appending(path: "web-reference.json").path)

    static var hasEvalSet: Bool {
        FileManager.default.fileExists(atPath: evalDir.appending(path: "ground-truth.json").path)
    }

    static var hasSeed: Bool {
        FileManager.default.fileExists(atPath: seedURL.path)
    }

    struct Truth {
        var trackId: Int
        var title: String
        var artist: String
        var bpm: Double
        var key: MusicalKey
        var keyDisputed: Bool
    }

    static func groundTruth() throws -> [Truth] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: evalDir.appending(path: "ground-truth.json"))) as? [String: Any]
        let tracks = json?["tracks"] as? [[String: Any]] ?? []
        return tracks.compactMap { t in
            guard let itunes = t["itunes"] as? [String: Any], let id = itunes["trackId"] as? Int,
                  let bpm = t["bpm"] as? Double, let keyText = t["key"] as? String, let key = Camelot.parseKey(keyText) else { return nil }
            return Truth(
                trackId: id, title: t["title"] as? String ?? "", artist: t["artist"] as? String ?? "", bpm: bpm,
                key: key, keyDisputed: t["keyDisputed"] as? Bool ?? false
            )
        }
    }

    struct WebNumbers {
        var bpm: Double
        var key: MusicalKey
        var energy: Int
    }

    static func webNumbers(_ object: [String: Any]) -> WebNumbers? {
        guard let bpm = object["bpm"] as? Double, let key = object["key"] as? [String: Any], let tonic = key["tonic"] as? Int,
              let mode = (key["mode"] as? String).flatMap(MusicalKey.Mode.init(rawValue:)), let energy = object["energy"] as? Int else { return nil }
        return WebNumbers(bpm: bpm, key: MusicalKey(tonic: tonic, mode: mode), energy: energy)
    }

    static func webReference() throws -> [Int: WebNumbers] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: webReferenceURL)) as? [String: Any]
        var out: [Int: WebNumbers] = [:]
        for row in json?["rows"] as? [[String: Any]] ?? [] {
            if let id = row["trackId"] as? Int, let numbers = webNumbers(row) { out[id] = numbers }
        }
        return out
    }

    /// The cached ffmpeg decode: interleaved stereo float at 44.1 kHz.
    static func loadF32(_ trackId: Int) -> [[Float]]? {
        guard let data = try? Data(contentsOf: evalDir.appending(path: "cache/\(trackId).f32")) else { return nil }
        let n = data.count / 8
        var l = [Float](repeating: 0, count: n), r = [Float](repeating: 0, count: n)
        data.withUnsafeBytes { raw in
            let f = raw.bindMemory(to: Float.self)
            for i in 0..<n {
                l[i] = f[2 * i]
                r[i] = f[2 * i + 1]
            }
        }
        return [l, r]
    }

    static func loadM4A(_ trackId: Int) -> Data? {
        try? Data(contentsOf: evalDir.appending(path: "cache/\(trackId).m4a"))
    }

    struct SeedTrack {
        var title: String
        var artist: String
        var appleId: Int?
        var previewURL: String?
        var country: String
        var web: WebNumbers?
    }

    static func seedTracks() throws -> [SeedTrack] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: seedURL)) as? [String: Any]
        return (json?["tracks"] as? [[String: Any]] ?? []).map { t in
            let url = t["url"] as? String ?? ""
            let country = url.firstMatch(of: /music\.apple\.com\/([a-z]{2})\//).map { String($0.1) } ?? "us"
            return SeedTrack(
                title: t["title"] as? String ?? "", artist: t["artist"] as? String ?? "",
                appleId: (t["appleId"] as? String).flatMap(Int.init), previewURL: t["previewUrl"] as? String,
                country: country, web: (t["analysis"] as? [String: Any]).flatMap(webNumbers)
            )
        }
    }

    /// The preview's bytes, in memory; a rotated URL is looked up again by Apple ID, as the web's tools do.
    static func fetchPreview(_ track: SeedTrack) async -> Data? {
        if let text = track.previewURL, let url = URL(string: text), let data = await get(url) { return data }
        guard let id = track.appleId,
              let lookup = URL(string: "https://itunes.apple.com/lookup?id=\(id)&country=\(track.country)"),
              let body = await get(lookup),
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let preview = results.first?["previewUrl"] as? String, let url = URL(string: preview) else { return nil }
        try? await Task.sleep(for: .seconds(3))
        return await get(url)
    }

    static func get(_ url: URL) async -> Data? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return nil }
        return data
    }

    static func bpmVerdict(_ estimate: Double, _ truth: Double) -> String {
        func within(_ a: Double, _ b: Double) -> Bool { abs(a - b) / b <= 0.02 }
        if within(estimate, truth) { return "ok" }
        if within(estimate * 2, truth) || within(estimate / 2, truth) { return "octave" }
        return "wrong"
    }

    static func name(_ key: MusicalKey) -> String {
        Camelot.musicalName(key)
    }

    static func row(_ id: Int, title: String, artist: String, _ a: AnalysisResult) -> [String: Any] {
        let f = a.features
        return [
            "id": id, "title": title, "artist": artist, "bpm": a.bpm, "key": name(a.key), "energy": a.energy,
            "webEnergy": a.webEnergy, "loudness": a.loudness,
            "features": [
                "lufs": f.lufs, "peakLoudness": f.peakLoudness, "lowLevel": f.lowLevel, "brightness": f.brightness,
                "onsetRate": f.onsetRate, "fluxMean": f.fluxMean, "pulseClarity": f.pulseClarity,
                "doubleRatio": f.doubleRatio, "offbeatRatio": f.offbeatRatio, "lowOffbeatRatio": f.lowOffbeatRatio,
                "kickConcentration": f.kickConcentration, "lowShare": f.lowShare, "midShare": f.midShare,
                "highShare": f.highShare, "crestDB": f.crestDB, "tuningStrength": f.tuningStrength, "bpm": f.bpm,
                "feltBPM": Energy.feltBPM(f), "energyRaw": Energy.raw(f), "webRaw": Energy.webRaw(f),
            ] as [String: Any],
        ]
    }

    static func write(_ rows: [[String: Any]], to name: String) throws {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: outputDir.appending(path: name))
    }
}
