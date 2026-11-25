// swift-tools-version: 6.4
// StarhopAnalysis: BPM, key and energy from audio. The web analyzer (web/src/lib/audio) ported to
// Accelerate, then improved (docs/spec/bpm-key.md). An empty stub until M1.
import PackageDescription

let package = Package(
    name: "StarhopAnalysis",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "StarhopAnalysis", targets: ["StarhopAnalysis"]),
    ],
    dependencies: [
        .package(path: "../StarhopCore"),
    ],
    targets: [
        .target(
            name: "StarhopAnalysis", dependencies: ["StarhopCore"],
            // The key reranker, compiled (Tools/analysis-train/export.sh --install; KeyReranker.swift).
            resources: [.copy("Models/KeyReranker.mlmodelc")]
        ),
        .testTarget(
            name: "StarhopAnalysisTests", dependencies: ["StarhopAnalysis", "StarhopCore"],
            // Two synthetic fixtures AVFoundation can't write (an MP3 and a FLAC); Tests/make-fixtures.py.
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
