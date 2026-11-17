import Foundation

/// What a djay database says about its own format: the version rows and whether the tables and columns the
/// reader needs are there (docs/spec/sources.md, "Fragility": "Fingerprint the schema and yap2 version
/// rows").
///
/// djay's format is undocumented and can change with any djay update, so the reader refuses a database
/// whose fingerprint isn't one it knows rather than guessing. When a new djay version turns out to read the
/// same, add its fingerprint to `recognizedFingerprints`.
public struct DjaySchemaFingerprint: Sendable, Hashable, CustomStringConvertible {
    /// `database2` rows in the `databaseInfo` collection, keyed-archived numbers.
    public var formatVersion: Int?
    public var modelVersion: Int?
    /// The `yap2` rows registering the analysis index the BPM and key come from.
    public var analysisIndexClass: String?
    public var analysisIndexClassVersion: String?
    public var analysisIndexVersionTag: String?
    /// The tables and columns the reader needs that aren't there, as `table.column`, sorted.
    public var missing: [String]

    public init(
        formatVersion: Int?,
        modelVersion: Int?,
        analysisIndexClass: String?,
        analysisIndexClassVersion: String?,
        analysisIndexVersionTag: String?,
        missing: [String] = []
    ) {
        self.formatVersion = formatVersion
        self.modelVersion = modelVersion
        self.analysisIndexClass = analysisIndexClass
        self.analysisIndexClassVersion = analysisIndexClassVersion
        self.analysisIndexVersionTag = analysisIndexVersionTag
        self.missing = missing
    }

    /// djay Pro's library on Nick's Mac, 2026-11-17.
    public static let recognized = DjaySchemaFingerprint(
        formatVersion: 2,
        modelVersion: 2,
        analysisIndexClass: "YapDatabaseSecondaryIndex",
        analysisIndexClassVersion: "1",
        analysisIndexVersionTag: "2"
    )

    /// Every fingerprint the reader knows how to read.
    public static let recognizedFingerprints: Set<DjaySchemaFingerprint> = [recognized]

    public var isRecognized: Bool {
        Self.recognizedFingerprints.contains(self)
    }

    public var description: String {
        let versions = [
            "format \(formatVersion.map(String.init) ?? "none")",
            "model \(modelVersion.map(String.init) ?? "none")",
            "index \(analysisIndexClass ?? "none") \(analysisIndexClassVersion ?? "none") tag \(analysisIndexVersionTag ?? "none")",
        ]
        let gaps = missing.isEmpty ? [] : ["missing " + missing.joined(separator: ", ")]
        return (versions + gaps).joined(separator: "; ")
    }
}

/// The tables and columns the reader uses, and how it reads the fingerprint.
enum DjaySchema {
    static let analysisIndexTable = "secondaryIndex_mediaItemAnalyzedDataIndex"
    static let analysisIndexExtension = "mediaItemAnalyzedDataIndex"
    /// The hand-set BPM, when djay keeps one. Optional: read only when the table is there.
    static let userDataIndexTable = "secondaryIndex_mediaItemUserDataIndex"

    static let requiredColumns: [String: Set<String>] = [
        "database2": ["rowid", "collection", "key", "data"],
        "yap2": ["extension", "key", "data"],
        analysisIndexTable: ["rowid", "bpm", "keySignatureIndex"],
    ]

    /// The collections in `database2` the reader takes records from.
    enum Collection {
        static let titles = "mediaItemTitleIDs"
        static let analyses = "mediaItemAnalyzedData"
        static let locations = "globalMediaItemLocations"
        static let userData = "mediaItemUserData"
        static let historyItems = "historySessionItems"
        static let historySessions = "historySessions"
        static let databaseInfo = "databaseInfo"
    }

    static func fingerprint(of database: ReadOnlySQLite) throws -> DjaySchemaFingerprint {
        var missing: [String] = []
        var present: [String: Set<String>] = [:]
        for (table, columns) in requiredColumns {
            let found = try database.columns(of: table)
            present[table] = found
            missing += columns.subtracting(found).map { "\(table).\($0)" }
        }
        var fingerprint = DjaySchemaFingerprint(
            formatVersion: nil, modelVersion: nil, analysisIndexClass: nil, analysisIndexClassVersion: nil,
            analysisIndexVersionTag: nil, missing: missing.sorted()
        )

        if present["yap2"]?.isSuperset(of: requiredColumns["yap2"] ?? []) == true {
            try database.forEachRow("SELECT key, data FROM yap2 WHERE extension = ?", [analysisIndexExtension]) { row in
                switch row.text(0) {
                case "class": fingerprint.analysisIndexClass = row.text(1)
                case "classVersion": fingerprint.analysisIndexClassVersion = row.text(1)
                case "versionTag": fingerprint.analysisIndexVersionTag = row.text(1)
                default: break
                }
            }
        }
        if present["database2"]?.isSuperset(of: requiredColumns["database2"] ?? []) == true {
            try database.forEachRow(
                "SELECT key, data FROM database2 WHERE collection = ?", [Collection.databaseInfo]
            ) { row in
                guard let data = row.blob(1) else { return }
                switch row.text(0) {
                case "formatVersion": fingerprint.formatVersion = archivedInteger(data)
                case "modelVersion": fingerprint.modelVersion = archivedInteger(data)
                default: break
                }
            }
        }
        return fingerprint
    }

    /// A number written with `NSKeyedArchiver`, as djay keeps its `databaseInfo` versions.
    static func archivedInteger(_ data: Data) -> Int? {
        guard let number = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSNumber.self, from: data) else {
            return nil
        }
        return number.intValue
    }
}
