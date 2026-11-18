import Foundation
import MixCheckEval
import StarhopCore

// mixcheck-eval [--record] [--ablate] [DATA]: prints hit@10, mean rank and MRR for the baseline and the mix
// check; --ablate adds the mix check with one factor out at a time; --record writes the two to recorded.json,
// the floor the test holds the mix check to.
var arguments = Array(CommandLine.arguments.dropFirst())
let record = arguments.contains("--record")
let ablate = arguments.contains("--ablate")
arguments.removeAll { $0 == "--record" || $0 == "--ablate" }
let url = arguments.first.map { URL(fileURLWithPath: $0) } ?? Evaluation.defaultData

func line(_ name: String, _ s: Evaluation.Score) -> String {
    name.padding(toLength: 10, withPad: " ", startingAt: 0)
        + String(format: " hit@10 %.3f  mean rank %.2f  MRR %.3f  (%d trials)", s.hitAt10, s.meanRank, s.mrr, s.trials)
}

/// The mix check on songs changed by `change`, so a factor's data is gone.
func without(_ change: @escaping @Sendable (inout Song) -> Void) -> Evaluation.RankFunction {
    let mix = Evaluation.ranker(.mixCheck)
    return { a, songs, known, graph in
        let changed = songs.map { song in
            var song = song
            change(&song)
            return song
        }
        return mix(changed.first { $0.id == a.id } ?? a, changed, known, graph)
    }
}

do {
    let library = try Evaluation.load(url)
    let report = Evaluation.run(library, data: url.lastPathComponent)
    print("\(report.data): \(report.songs) songs, \(report.transitions) transitions, \(report.folds) folds of \(Int(report.holdOut * 100))% hidden")
    for ranker in Evaluation.Ranker.allCases {
        if let s = report.score(ranker) { print(line(ranker.rawValue, s)) }
    }
    if ablate {
        let mix = Evaluation.ranker(.mixCheck)
        let variants: [(String, Evaluation.RankFunction)] = [
            ("-genre", without { $0.genres = []; $0.tags = []; $0.releaseDate = nil }),
            ("-energy", without { $0.energy = nil; $0.energyOverride = nil }),
            ("-graph", { a, songs, known, _ in mix(a, songs, known, TransitionGraph([])) }),
            ("sure keys", without { if let key = $0.effectiveKey { $0.keyOverride = key } }),
        ]
        for (name, s) in Evaluation.run(library, rankers: variants).sorted(by: { $0.key < $1.key }) {
            print(line(name, s))
        }
    }
    if let b = report.score(.baseline), let m = report.score(.mixCheck) {
        print(m.hitAt10 > b.hitAt10
            ? "The mix check beats the baseline on hit@10."
            : "The mix check doesn't beat the baseline on hit@10: ship the baseline order with the mix check's words.")
    }
    if record {
        try Evaluation.encode(report).write(to: Evaluation.recordURL)
        print("Recorded to \(Evaluation.recordURL.path)")
    }
} catch {
    FileHandle.standardError.write(Data("mixcheck-eval: \(error)\n".utf8))
    exit(1)
}
