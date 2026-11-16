// swift-tools-version: 6.4
// StarhopCore: the pure-Swift heart of Starhop (model, Camelot, graph and paths, notes parser, matching,
// mix check, exports). Foundation only, no other Apple frameworks, so everything runs headless with
// `swift test` on the Mac. It returns values, never user-facing text.
import PackageDescription

let package = Package(
    name: "StarhopCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "StarhopCore", targets: ["StarhopCore"]),
    ],
    targets: [
        .target(name: "StarhopCore"),
        .testTarget(name: "StarhopCoreTests", dependencies: ["StarhopCore"]),
    ],
    swiftLanguageModes: [.v6]
)
