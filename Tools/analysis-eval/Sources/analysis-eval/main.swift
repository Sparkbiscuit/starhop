import AnalysisEval
import Foundation

let usage = """
    analysis-eval features <audio dir> [--pipeline clip|file] [--set NAME] [--decoder auto|audiotoolbox|f32] [--out FILE] [--partial] [--merge] [--clip-seconds N] [--cache FILE] [--data DIR]
        Reads every audio file in the folder through the Swift analyzer and writes one JSON line per track
        (the format is in the README). --pipeline clip (the default) reads the first 45 seconds as the app
        reads a preview; --pipeline file reads each whole file with FullTrackAnalyzer, as the app reads an
        import (--decoder doesn't apply). With --set the lines go to data/NAME/features.jsonl, for the
        labelled songs only, and a set with songs the folder lacks is not written unless --partial. Without
        --set they go to --out, or stdout. The file's name without its extension is the track id. --merge (with
        --set) reads only the labelled songs the folder has and adds their lines to the set's cache, replacing
        a line with the same id: for a set read in batches because its audio can't be held at once (the fetch
        script). --clip-seconds N (clip pipeline) keeps only the first N seconds of each file, to read a longer
        clip at preview length. --cache FILE (with --set) names the file in data/NAME/ the lines go to, instead of
        features.jsonl: a set may keep a second reading of the same audio (data/giantsteps/features-clip30.jsonl).
    analysis-eval score <set> [--songs] [--record] [--features FILE] [--labels FILE] [--data DIR]
        Joins data/<set>/labels.json with its cached features and prints every metric with its count, by split
        and by genre. --songs lists each song. --record writes the scores to recorded.json, the floor
        RecordedTests holds the cache to. --labels FILE reads the truth from a file outside data/ (a set whose
        labels must stay out of the repo); <set> may then be left out, and the features default to
        features.jsonl beside the labels. Such a set can't be recorded.
    analysis-eval sets
        Lists the sets under data/.
    """

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("analysis-eval: \(message)\n".utf8))
    exit(1)
}

/// A flag's value, removed from `arguments`.
func take(_ flag: String, from arguments: inout [String]) -> String? {
    guard let index = arguments.firstIndex(of: flag) else { return nil }
    guard index + 1 < arguments.count else { fail("\(flag) needs a value") }
    let value = arguments[index + 1]
    arguments.removeSubrange(index...(index + 1))
    return value
}

func takeSwitch(_ flag: String, from arguments: inout [String]) -> Bool {
    guard let index = arguments.firstIndex(of: flag) else { return false }
    arguments.remove(at: index)
    return true
}

func finish(_ arguments: [String], expecting count: Int) {
    finish(arguments, expecting: count...count)
}

func finish(_ arguments: [String], expecting counts: ClosedRange<Int>) {
    if let stray = arguments.first(where: { $0.hasPrefix("--") }) { fail("unknown option \(stray)\n\n\(usage)") }
    guard counts.contains(arguments.count) else {
        let wanted = counts.lowerBound == counts.upperBound ? "\(counts.lowerBound)" : "\(counts.lowerBound) or \(counts.upperBound)"
        fail("expected \(wanted) argument\(counts.upperBound == 1 ? "" : "s"), got \(arguments.count)\n\n\(usage)")
    }
}

var arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else {
    print(usage)
    exit(0)
}
let command = arguments.removeFirst()
let dataOverride = take("--data", from: &arguments).map { URL(fileURLWithPath: $0, isDirectory: true) }
let data = dataOverride ?? EvalPaths.data

switch command {
case "features":
    let set = take("--set", from: &arguments)
    let outPath = take("--out", from: &arguments)
    let decoderFlag = take("--decoder", from: &arguments)
    let pipelineName = take("--pipeline", from: &arguments) ?? Extraction.Pipeline.clip.rawValue
    let partial = takeSwitch("--partial", from: &arguments)
    let merge = takeSwitch("--merge", from: &arguments)
    let clipSeconds = take("--clip-seconds", from: &arguments).flatMap { Double($0) }
    let cacheName = take("--cache", from: &arguments) ?? "features.jsonl"
    finish(arguments, expecting: 1)
    if merge && (set == nil || outPath != nil) { fail("--merge adds to a set's cache: it needs --set and no --out") }
    guard let pipeline = Extraction.Pipeline(rawValue: pipelineName) else { fail("--pipeline is clip or file") }
    if pipeline == .file, decoderFlag != nil { fail("--decoder is for the clip pipeline; the whole-file analyzer has its own reader") }
    let decoderName = decoderFlag ?? "auto"
    let choice: Extraction.Choice
    switch decoderName {
    case "auto": choice = .auto
    default:
        guard let decoder = Extraction.Decoder(rawValue: decoderName) else { fail("--decoder is auto, audiotoolbox or f32") }
        choice = .only(decoder)
    }
    let directory = URL(fileURLWithPath: arguments[0], isDirectory: true)
    var labels: LabelSet?
    if let set {
        do { labels = try LabelSet.load(set, data: data) } catch { fail("\(error)") }
    }
    let run: Extraction.Run
    do {
        let progress: @Sendable (String) -> Void = { id in
            FileHandle.standardError.write(Data("  \(id)\n".utf8))
        }
        switch pipeline {
        case .clip:
            run = try Extraction.run(directory: directory, only: labels?.tracks.map(\.id), choice: choice, seconds: clipSeconds, progress: progress)
        case .file:
            run = try await Extraction.runFiles(directory: directory, only: labels?.tracks.map(\.id), progress: progress)
        }
    } catch {
        fail("can't read \(directory.path): \(error)")
    }
    for failure in run.failures { FileHandle.standardError.write(Data("failed: \(failure.id): \(failure.reason)\n".utf8)) }
    if !run.noAudio.isEmpty && !merge {
        let shown = run.noAudio.prefix(5).joined(separator: ", ")
        let more = run.noAudio.count > 5 ? " and \(run.noAudio.count - 5) more" : ""
        FileHandle.standardError.write(Data("no audio in the folder for \(run.noAudio.count) labelled songs: \(shown)\(more)\n".utf8))
    }
    let incomplete = !run.failures.isEmpty || (!merge && !run.noAudio.isEmpty)
    if let set, incomplete, !partial, !merge {
        fail("\(run.lines.count) of \(labels?.tracks.count ?? 0) songs read; not writing a partial cache for \(set) (--partial writes it anyway)")
    }
    do {
        let encoded = try FeatureFile.encode(run.lines)
        if let set, merge {
            let target = LabelSet.directory(set, data: data).appending(path: cacheName)
            let total = try FeatureFile.merge(run.lines, into: target, order: labels?.tracks.map(\.id) ?? [])
            print("merged \(run.lines.count) lines into \(target.path): \(total) in all")
        } else if let set, outPath == nil {
            let target = LabelSet.directory(set, data: data).appending(path: cacheName)
            try FeatureFile.write(run.lines, to: target)
            print("wrote \(run.lines.count) lines to \(target.path)")
        } else if let outPath {
            try FeatureFile.write(run.lines, to: URL(fileURLWithPath: outPath))
            print("wrote \(run.lines.count) lines to \(outPath)")
        } else {
            FileHandle.standardOutput.write(encoded)
        }
    } catch {
        fail("\(error)")
    }
    exit(incomplete ? 2 : 0)

case "score":
    let showSongs = takeSwitch("--songs", from: &arguments)
    let record = takeSwitch("--record", from: &arguments)
    let featuresPath = take("--features", from: &arguments)
    let labelsPath = take("--labels", from: &arguments)
    finish(arguments, expecting: labelsPath == nil ? 1...1 : 0...1)
    let set = arguments.first
    if record && featuresPath != nil { fail("--record scores the set's own cache; drop --features") }
    if record && labelsPath != nil { fail("--record is for the sets under data/; labels from --labels stay out of the repo and can't be recorded") }
    do {
        let features = featuresPath.map { URL(fileURLWithPath: $0) }
        let scoring: Scoring
        if let labelsPath {
            scoring = try Scoring.load(labelsFile: URL(fileURLWithPath: labelsPath), set: set, features: features)
        } else if let set {
            scoring = try Scoring.load(set, data: data, features: features)
        } else {
            fail("score needs a set")
        }
        print(Report.render(scoring))
        if showSongs {
            print("")
            print(Report.songs(scoring))
        }
        if record {
            guard scoring.missing.isEmpty else { fail("not recording: \(scoring.missing.count) labelled songs have no features") }
            var file = (try? RecordedFile.read()) ?? RecordedFile()
            let entry = RecordedFile.entry(for: scoring, on: RecordedFile.today())
            file.sets[scoring.labels.set] = entry
            try file.write()
            print("")
            print("Recorded \(scoring.labels.set) to \(EvalPaths.recorded.path)")
            print(Report.recordedSummary(entry))
        }
    } catch {
        fail("\(error)")
    }

case "sets":
    finish(arguments, expecting: 0)
    for set in LabelSet.available(data: data) {
        let labels = try LabelSet.load(set, data: data)
        let cached = FileManager.default.fileExists(atPath: FeatureFile.url(set: set, data: data).path)
        print("\(set)  \(labels.kind.rawValue)  \(labels.tracks.count) songs  \(cached ? "features cached" : "no features")")
    }

default:
    fail("unknown command \(command)\n\n\(usage)")
}
