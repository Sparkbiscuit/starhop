// swift-tools-version: 6.4
// The mix check's hold-out evaluation (docs/spec/mix-check.md, Evaluation): hide 20% of the saved
// transitions ten times, rank every song as a next song after each hidden pair's first song, and count how
// often the hidden second song lands in the top 10, for the mix check and for the baseline (the web's
// compatScore, the Song Picker's order).
//
//   swift run --package-path Tools/mixcheck-eval mixcheck-eval [--record] [DATA]
//   swift test --package-path Tools/mixcheck-eval
//
// DATA defaults to Nick's enriched library in the main checkout (gitignored: it's his). The test fails when
// the mix check's hit@10 drops below recorded.json, and skips when the data isn't on this Mac.
import PackageDescription

let package = Package(
    name: "mixcheck-eval",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../../Packages/StarhopCore")],
    targets: [
        .target(name: "MixCheckEval", dependencies: [.product(name: "StarhopCore", package: "StarhopCore")]),
        .executableTarget(name: "mixcheck-eval", dependencies: ["MixCheckEval"]),
        .testTarget(name: "MixCheckEvalTests", dependencies: ["MixCheckEval"]),
    ],
    swiftLanguageModes: [.v6]
)
