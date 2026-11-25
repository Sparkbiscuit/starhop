import Foundation
import StarhopAnalysis
import StarhopCore

/// The report `score` prints: every metric in the plan's section 2 with the count behind it, by split and by
/// genre, against the target for the kind of set.
public enum Report {
    /// A target from docs/spec/bpm-key.md. `percent` is 0 to 100, MIREX is 0 to 1 and handled by its own row.
    struct Target {
        var value: Double
        /// True for a ceiling (clash 12% or less).
        var atMost = false
        var text: String

        func met(_ measured: Double) -> Bool {
            atMost ? measured <= value + 1e-9 : measured >= value - 1e-9
        }
    }

    struct Row {
        var name: String
        var target: Target?
        /// The cell for a group, and the number the target is judged on.
        var cell: (Metrics) -> String
        var measure: (Metrics) -> Double?
    }

    static func fraction(_ k: Int, _ n: Int) -> String {
        guard let p = Metrics.percent(k, of: n) else { return "-" }
        return String(format: "%d/%d  %.1f%%", k, n, p)
    }

    static func rows(kind: LabelSet.Kind) -> [Row] {
        let whole = kind == .file
        func target(_ percent: Double, _ text: String, atMost: Bool = false) -> Target {
            Target(value: percent, atMost: atMost, text: text)
        }
        return [
            Row(
                name: "BPM within 2%, folded", target: target(98, "98%"),
                cell: { fraction($0.bpmFolded, $0.bpmN) }, measure: { $0.bpmFoldedPercent }
            ),
            Row(
                name: "BPM within 2%, strict", target: target(93, "93%"),
                cell: { fraction($0.bpmStrict, $0.bpmN) }, measure: { $0.bpmStrictPercent }
            ),
            Row(
                name: "Key exact (confirmed)", target: target(whole ? 70 : 62, whole ? "70%" : "62%"),
                cell: { fraction($0.keyExact, $0.keyN) }, measure: { $0.keyExactPercent }
            ),
            Row(
                name: "Key MIREX weighted", target: whole ? target(77, "0.77") : nil,
                cell: { $0.keyN == 0 ? "-" : String(format: "%.3f  (%d keys)", $0.mirex, $0.keyN) },
                measure: { $0.keyN == 0 ? nil : 100 * $0.mirex }
            ),
            Row(
                name: "Key in top two", target: whole ? target(88, "88%") : nil,
                cell: { fraction($0.keyTop2, $0.keyN) }, measure: { $0.keyTop2Percent }
            ),
            Row(
                name: "Key in top three", target: whole ? nil : target(90, "90%"),
                cell: { fraction($0.keyTop3, $0.keyN) }, measure: { $0.keyTop3Percent }
            ),
            Row(
                name: "Clash (not exact/rel./fifth)", target: whole ? target(12, "12% or less", atMost: true) : nil,
                cell: { fraction($0.clash, $0.keyN) }, measure: { $0.clashPercent }
            ),
        ]
    }

    /// The extra rows: how the confirmed keys split by relation, and the all-songs key row RESULTS.md also gives.
    static func detailRows() -> [Row] {
        [
            Row(
                name: "  exact / fifth / relative / parallel / wrong", target: nil,
                cell: { $0.keyN == 0 ? "-" : "\($0.keyExact) / \($0.fifth) / \($0.relative) / \($0.parallel) / \($0.wrong)" },
                measure: { _ in nil }
            ),
            Row(
                name: "  key exact, every key label", target: nil,
                cell: { fraction($0.keyAllExact, $0.keyAllN) }, measure: { _ in nil }
            ),
            Row(name: "  songs scored", target: nil, cell: { "\($0.songs)" }, measure: { _ in nil }),
        ]
    }

    static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    /// A table: a header, then rows of cells, columns padded to fit.
    static func table(_ header: [String], _ rows: [[String]]) -> String {
        let all = [header] + rows
        let widths = (0..<header.count).map { c in all.map { $0[c].count }.max() ?? 0 }
        return all.map { row in
            row.enumerated().map { pad($0.element, widths[$0.offset]) }.joined(separator: "  ").trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    }

    public static func render(_ scoring: Scoring) -> String {
        let labels = scoring.labels
        let kind = labels.kind
        var out: [String] = []
        let confirmed = labels.tracks.filter(\.hasConfirmedKey).count
        out.append("\(labels.set): \(kind == .file ? "whole tracks" : "30 second previews"), \(labels.tracks.count) labelled songs, \(confirmed) with a confirmed key")
        out.append("features: \(scoring.provenance.isEmpty ? "none" : scoring.provenance); \(scoring.tracks.count) of \(labels.tracks.count) songs scored")
        if scoring.lines.contains(where: { $0.keyFeatures != nil }) {
            out.append(KeyReranker.bundled == nil
                ? "NOTE: the key reranker didn't load, so whole-file keys are in the template order (Packages/StarhopAnalysis/Sources/StarhopAnalysis/Models)."
                : "keys: whole-file lines ranked by this build's key reranker (version \(Analyzer.version)) from their keyFeatures")
        }
        let versions = Set(scoring.lines.map(\.analyzerVersion))
        if versions != [Analyzer.version], !versions.isEmpty {
            out.append("NOTE: the cache was made by analyzer version \(versions.sorted().map(String.init).joined(separator: ", ")); this build is version \(Analyzer.version). If the DSP changed, refresh the cache from audio (README, The limit).")
        }
        if !scoring.missing.isEmpty {
            out.append("NOT SCORED, no features: " + scoring.missing.map(\.display).joined(separator: "; "))
        }
        if !scoring.unlabelled.isEmpty {
            out.append("ignored, no label: " + scoring.unlabelled.joined(separator: ", "))
        }

        // By split.
        var columns: [(String, Metrics, Timing)] = [
            ("pooled", scoring.all, Timing(scoring.evaluated)),
            ("tuning", scoring.metrics(split: Split.tuning), Timing(scoring.tracks.filter { $0.label.split == Split.tuning })),
            ("held-out", scoring.metrics(split: Split.heldout), Timing(scoring.tracks.filter { $0.label.split == Split.heldout })),
        ]
        if scoring.hasTrain {
            columns.append(("train", scoring.metrics(split: Split.train), Timing(scoring.tracks.filter { $0.label.split == Split.train })))
        }
        out.append("")
        out.append("By split (target is judged on the pooled column\(scoring.hasTrain ? ", which leaves out the training songs a model learns from" : ""); small groups swing by several points a song)")
        out.append(splitTable(kind: kind, columns: columns))

        // Tempo error types: what the wrong tempos are, which is what a fix has to know.
        if columns[0].1.bpmN > 0 {
            out.append("")
            out.append("Tempo errors: the detected tempo against the published one (correct is within 2%; a ratio is within 4% of it)")
            let errorColumns: [(String, TempoErrors)] = [("pooled", scoring.tempoErrors())]
                + [(Split.tuning, "tuning"), (Split.heldout, "held-out")].map { ($0.1, scoring.tempoErrors(split: $0.0)) }
                + (scoring.hasTrain ? [("train", scoring.tempoErrors(split: Split.train))] : [])
            var errorRows: [[String]] = []
            for kind in TempoError.allCases {
                errorRows.append([kind.rawValue] + errorColumns.map { fraction($0.1[kind], $0.1.n) })
            }
            out.append(table(["error"] + errorColumns.map(\.0), errorRows))
        }

        // By genre.
        let genreColumns = labels.genres.map { genre in (genre, scoring.metrics(genre: genre)) }
        out.append("")
        out.append("By genre")
        var genreRows: [[String]] = []
        for row in rows(kind: kind) + detailRows() {
            genreRows.append([row.name] + genreColumns.map { $0.1.songs == 0 ? "-" : row.cell($0.1) })
        }
        out.append(table(["metric"] + genreColumns.map(\.0), genreRows))

        // What a song would get: a preview keeps its tempo only when the beat is sure.
        if kind == .preview, scoring.storedTempos().n > 0 {
            out.append("")
            out.append(String(
                format: "Stored tempos (a preview keeps its tempo at confidence %.2f or more; the BPM rows above judge every tempo read)",
                Analyzer.minPreviewTempoConfidence
            ))
            out.append(storedTable(scoring))
        }
        return out.joined(separator: "\n")
    }

    static func splitTable(kind: LabelSet.Kind, columns: [(String, Metrics, Timing)]) -> String {
        var body: [[String]] = []
        for row in rows(kind: kind) {
            let pooled = columns[0].1
            var status = ""
            if let target = row.target {
                if let measured = row.measure(pooled) {
                    status = target.met(measured) ? "met" : "short"
                } else {
                    status = "not measured"
                }
            }
            body.append([row.name, row.target?.text ?? "none"] + columns.map { row.cell($0.1) } + [status])
        }
        for row in detailRows() {
            body.append([row.name, ""] + columns.map { row.cell($0.1) } + [""])
        }
        let limit = kind == .file ? "about 1 s on an iPhone (needs a device)" : "under 400 ms per clip"
        let times = columns.map { $0.2.n == 0 ? "-" : String(format: "mean %.0f, max %.0f ms", $0.2.meanAnalysisMs, $0.2.maxAnalysisMs) }
        body.append(["Analysis time per track", limit] + times + [""])
        return table(["metric", "target"] + columns.map(\.0) + [""], body)
    }

    /// Every song with its truth and what the analyzer said, as RESULTS.md's full output lays it out.
    public static func songs(_ scoring: Scoring) -> String {
        func name(_ key: MusicalKey) -> String {
            Camelot.musicalName(key)
        }
        var rows: [[String]] = []
        for t in scoring.tracks {
            let truthKey = t.label.labelledKey.map { name($0) + (t.label.hasConfirmedKey ? "" : "*") } ?? "-"
            let truth = truthKey + " " + (t.label.bpm.map { String(format: "%g", $0) } ?? "-")
            let found = (t.line.keyConfidence > 0 ? name(t.line.key) : "none") + " " + String(format: "%g", t.line.bpm)
            rows.append([
                t.label.split == Split.heldout ? "held" : t.label.split == Split.train ? "train" : "tune", t.label.genre, t.label.display, truth, found,
                t.relation?.rawValue ?? "-", t.verdict?.rawValue ?? "-", t.tempoError?.rawValue ?? "-",
                t.label.countedBPM.map { String(format: "%.3f", t.line.bpm / $0) } ?? "-", t.keyRank.map(String.init) ?? "-",
                t.line.analysisMs.map { String(format: "%.0f", $0) } ?? "-",
            ])
        }
        return table(["split", "genre", "song", "truth", "detected", "key", "bpm", "tempo", "x", "rank", "ms"], rows)
            + "\n* key not confirmed (left out of the key metrics). bpm: strict within 2%, folded only at double or half, wrong. tempo: what kind of error (x2, x1/2, x3/2, x2/3, x4/3, x3/4, other; correct within 2%). x: detected over published. rank: the truth's place in the key answer."
    }

    /// What `--record` printed beside the report: the recorded entry as one line per split.
    public static func recordedSummary(_ entry: RecordedFile.Entry) -> String {
        entry.scores.sorted { $0.key < $1.key }.map { split, m in
            "  \(split): strict \(m.bpmStrict)/\(m.bpmN), folded \(m.bpmFolded)/\(m.bpmN), key exact \(m.keyExact)/\(m.keyN)"
        }.joined(separator: "\n")
    }
}
