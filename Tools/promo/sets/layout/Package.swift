// swift-tools-version: 6.4
// set-layout: a crate's Star Map positions, from the app's own NetworkLayout (StarhopCore), for the famous-set skies
// (Tools/promo/sets/set_sky.py). Reads the crate's Starhop Demo.segue.json, writes each song's Links-view position.
import PackageDescription

let package = Package(
    name: "set-layout",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../../../../Packages/StarhopCore")],
    targets: [.executableTarget(name: "set-layout", dependencies: [.product(name: "StarhopCore", package: "StarhopCore")])],
    swiftLanguageModes: [.v6]
)
