// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "StarhopSiteTools",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../../Packages/StarhopCore")],
    targets: [
        .executableTarget(name: "export-starmap", dependencies: [.product(name: "StarhopCore", package: "StarhopCore")])
    ]
)
