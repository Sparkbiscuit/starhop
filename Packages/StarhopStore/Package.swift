// swift-tools-version: 6.4
// StarhopStore: the GRDB database, migrations, repositories, CKSyncEngine sync and backups (.starhop.json).
// GRDB is the app's one third-party dependency (MIT licence); Package.resolved is committed so every
// build gets the same version.
import PackageDescription

let package = Package(
    name: "StarhopStore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "StarhopStore", targets: ["StarhopStore"]),
    ],
    dependencies: [
        .package(path: "../StarhopCore"),
        // For the tests only: the djay importer's songs, from StarhopSources, going through the store.
        .package(path: "../StarhopSources"),
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
    ],
    targets: [
        .target(
            name: "StarhopStore",
            dependencies: [
                "StarhopCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "StarhopStoreTests",
            dependencies: [
                "StarhopStore",
                "StarhopCore",
                "StarhopSources",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
