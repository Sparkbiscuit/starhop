import Foundation
import StarhopAnalysis

/// Audio in, feature lines out: the one place that runs the analyzer.
///
/// The clip pipeline is `Analyzer.analyze` over the first 45 seconds, which is what the app does with an Apple
/// preview. The whole-file pipeline (step 1) plugs in beside it: a second `pipeline` name, the same
/// `FeatureLine`, with `keyFeatures` filled in. Scoring doesn't change.
public enum Extraction {
    public enum Decoder: String, Sendable, CaseIterable {
        /// `PreviewDecoder`, the app's own: any file AudioToolbox reads, in memory.
        case audiotoolbox
        /// Raw interleaved stereo float at 44.1 kHz, what the web harness's fetch.ts leaves in cache/.
        case f32

        var fileExtensions: [String] {
            switch self {
            case .audiotoolbox: ["m4a", "mp3", "wav", "aif", "aiff", "caf", "aac", "flac"]
            case .f32: ["f32"]
            }
        }
    }

    public enum Choice: Sendable {
        /// The app's decoder where a file has one, the f32 where that's all there is.
        case auto
        case only(Decoder)
    }

    public enum ExtractionError: Error, CustomStringConvertible {
        case noAudio(String)
        case unreadable(String)

        public var description: String {
            switch self {
            case .noAudio(let id): "no audio file for \(id)"
            case .unreadable(let why): why
            }
        }
    }

    /// The audio files in `directory` by id (the file name without its extension), each with the decoder that
    /// will read it. A folder holding both an .m4a and an .f32 of one id (the web cache does) gives the app's
    /// decoder under `.auto`.
    public static func audioFiles(in directory: URL, choice: Choice = .auto) throws -> [String: (url: URL, decoder: Decoder)] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        var found: [String: (url: URL, decoder: Decoder)] = [:]
        let order: [Decoder] = switch choice {
        case .auto: [.audiotoolbox, .f32]
        case .only(let decoder): [decoder]
        }
        for decoder in order {
            for name in names {
                let url = directory.appending(path: name)
                let ext = url.pathExtension.lowercased()
                guard decoder.fileExtensions.contains(ext) else { continue }
                let id = url.deletingPathExtension().lastPathComponent
                if found[id] == nil { found[id] = (url, decoder) }
            }
        }
        return found
    }

    /// One track through the clip pipeline.
    public static func clipLine(id: String, url: URL, decoder: Decoder, tempoRange: Range<Double> = Analyzer.defaultTempoRange) throws -> FeatureLine {
        let clock = ContinuousClock()
        var audio: DecodedAudio?
        let decodeTime = try clock.measure {
            audio = try decode(url, decoder)
        }
        guard let audio else { throw ExtractionError.unreadable("\(url.lastPathComponent): nothing decoded") }
        var result: AnalysisResult?
        let analysisTime = clock.measure {
            result = Analyzer.analyze(channels: audio.channels, sampleRate: audio.sampleRate, tempoRange: tempoRange)
        }
        guard let result else { throw ExtractionError.unreadable("\(url.lastPathComponent): no result") }
        return FeatureLine(
            id: id, pipeline: "clip", decoder: decoder.rawValue, sampleRate: audio.sampleRate, tempoRange: tempoRange, result: result,
            decodeMs: milliseconds(decodeTime), analysisMs: milliseconds(analysisTime)
        )
    }

    static func decode(_ url: URL, _ decoder: Decoder) throws -> DecodedAudio {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: url)
        } catch {
            throw ExtractionError.unreadable("\(url.lastPathComponent): \(error.localizedDescription)")
        }
        switch decoder {
        case .audiotoolbox:
            do {
                return try PreviewDecoder.decode(bytes)
            } catch {
                throw ExtractionError.unreadable("\(url.lastPathComponent): \(error)")
            }
        case .f32:
            return try decodeF32(bytes)
        }
    }

    /// Interleaved stereo float, native byte order, at 44.1 kHz.
    static func decodeF32(_ bytes: Data) throws -> DecodedAudio {
        let frames = bytes.count / 8
        guard frames > 0 else { throw ExtractionError.unreadable("an f32 file holds no samples") }
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        bytes.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Float.self)
            for i in 0..<frames {
                left[i] = samples[2 * i]
                right[i] = samples[2 * i + 1]
            }
        }
        return DecodedAudio(channels: [left, right], sampleRate: 44100)
    }

    /// Milliseconds to a tenth.
    static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        let ms = Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
        return (ms * 10).rounded() / 10
    }

    public struct Run: Sendable {
        public var lines: [FeatureLine] = []
        /// Ids that wouldn't read, with why.
        public var failures: [(id: String, reason: String)] = []
        /// Ids asked for with no audio file.
        public var noAudio: [String] = []
    }

    /// Every file in `directory` (or just `only`'s ids), one at a time so the timings are clean, in id order
    /// (or `only`'s order).
    public static func run(
        directory: URL, only: [String]? = nil, choice: Choice = .auto, progress: (@Sendable (String) -> Void)? = nil
    ) throws -> Run {
        let files = try audioFiles(in: directory, choice: choice)
        let ids = only ?? files.keys.sorted()
        var run = Run()
        for id in ids {
            guard let file = files[id] else {
                run.noAudio.append(id)
                continue
            }
            progress?(id)
            do {
                run.lines.append(try clipLine(id: id, url: file.url, decoder: file.decoder))
            } catch {
                run.failures.append((id, String(describing: error)))
            }
        }
        return run
    }
}
