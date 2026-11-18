// swift-tools-version: 6.4
// The analyzer's evaluation harness and its gate (docs/plans/analyzer.md, step 2; docs/spec/bpm-key.md,
// Targets). `features` reads a folder of audio through the Swift analyzer and writes one JSON line per track;
// `score` joins those lines with a set's labels and prints every metric in the plan's section 2, with counts,
// by split and by genre; `--record` stores the scores in recorded.json, the floor RecordedTests holds the
// cached features to: a drop of more than 2 points in key exact or 1 point in BPM fails.
//
//   swift run -c release --package-path Tools/analysis-eval --scratch-path build/analysis-eval-run analysis-eval score previews-71
//   swift test --package-path Tools/analysis-eval --scratch-path build/analysis-eval-test
//
// Read the README first: what's in data/, the feature format, and why cached features gate only what runs
// after them.
import PackageDescription

let package = Package(
    name: "analysis-eval",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../../Packages/StarhopCore"),
        .package(path: "../../Packages/StarhopAnalysis"),
    ],
    targets: [
        .target(
            name: "AnalysisEval",
            dependencies: [
                .product(name: "StarhopCore", package: "StarhopCore"),
                .product(name: "StarhopAnalysis", package: "StarhopAnalysis"),
            ]
        ),
        .executableTarget(name: "analysis-eval", dependencies: ["AnalysisEval"]),
        .testTarget(name: "AnalysisEvalTests", dependencies: ["AnalysisEval"]),
    ],
    swiftLanguageModes: [.v6]
)
