// swift-tools-version: 6.4
// StarhopSources: where songs and their BPM and key come from. Apple Music (MusicKit), the djay library
// (Mac), rekordbox XML, CSV, notes text, music files and tags, iTunesLibrary (Mac), GetSongBPM, and
// ShazamKit (1.1). The djay reader is the first (M1 step 4); it uses the system SQLite, read-only.
import PackageDescription

let package = Package(
    name: "StarhopSources",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "StarhopSources", targets: ["StarhopSources"]),
    ],
    dependencies: [
        .package(path: "../StarhopCore"),
    ],
    targets: [
        .target(name: "StarhopSources", dependencies: ["StarhopCore"]),
        .testTarget(name: "StarhopSourcesTests", dependencies: ["StarhopSources", "StarhopCore"]),
    ],
    swiftLanguageModes: [.v6]
)
