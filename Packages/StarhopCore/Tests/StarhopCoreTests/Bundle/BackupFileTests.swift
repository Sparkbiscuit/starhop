import Foundation
import Testing
@testable import StarhopCore

@Suite("Backup files")
struct BackupFileTests {
    func read(_ json: String) throws(BackupFileError) -> BackupFile {
        try BackupFile.read(Data(json.utf8))
    }

    func error(_ json: String) -> BackupFileError? {
        do {
            _ = try read(json)
            return nil
        } catch {
            return error
        }
    }

    @Test("Reads a web bundle as version 1")
    func readsWebBundle() throws {
        let file = try BackupFile.read(BundleFixture.data())
        guard case let .web(bundle) = file else {
            Issue.record("expected a web bundle")
            return
        }
        #expect(file.app == .segue)
        #expect(bundle == BundleFixture.bundle())
    }

    @Test("Reads a native backup as version 2")
    func readsNativeBackup() throws {
        let backup = StarhopBackup(snapshot: BundleFixture.bundle().snapshot(), exportedAt: BundleFixture.date(100))
        let file = try BackupFile.read(backup.encoded())
        #expect(file == .native(backup))
        #expect(file.app == .starhop)
    }

    @Test("Only segue and starhop files are libraries")
    func appKey() {
        #expect(BackupApp.allCases.map(\.rawValue) == ["segue", "starhop"])
        #expect(error(#"{"app":"rekordbox","version":1}"#) == .unknownApp("rekordbox"))
        #expect(error(#"{"version":1,"tracks":[]}"#) == .missingApp)
        #expect(error(#"{"app":7,"version":1}"#) == .missingApp)
    }

    @Test("Anything that isn't a JSON object is refused")
    func notAnObject() {
        #expect(error("") == .notJSONObject)
        #expect(error("not json") == .notJSONObject)
        #expect(error(#"[{"app":"segue"}]"#) == .notJSONObject)
        #expect(error(#""segue""#) == .notJSONObject)
    }

    @Test("Each app's version must match")
    func versions() {
        #expect(error(#"{"app":"segue","version":2}"#) == .unsupportedVersion(.segue, 2))
        #expect(error(#"{"app":"starhop","version":1}"#) == .unsupportedVersion(.starhop, 1))
        #expect(error(#"{"app":"starhop","version":3}"#) == .unsupportedVersion(.starhop, 3))
        #expect(error(#"{"app":"segue"}"#) == .unsupportedVersion(.segue, nil))
    }

    @Test("A broken record says where it broke")
    func malformed() {
        #expect(error(#"{"app":"segue","version":1,"tracks":"nope"}"#) == .malformed(codingPath: ["tracks"]))
        #expect(error(#"{"app":"segue","version":1,"tracks":[{"title":"No ID"}]}"#) == .malformed(codingPath: ["tracks", "[0]", "id"]))
        #expect(error(#"{"app":"starhop","version":2,"songs":[{"id":"am:1"}]}"#) == .malformed(codingPath: ["songs", "[0]", "title"]))
    }

    @Test("A minimal web bundle needs only its header")
    func minimal() throws {
        let file = try read(#"{"app":"segue","version":1}"#)
        #expect(file == .web(WebBundle()))
        #expect(file.snapshot() == LibrarySnapshot())
    }
}

@Suite("Native backup")
struct StarhopBackupTests {
    @Test("Round-trips through its file with nothing lost")
    func roundTrip() throws {
        var snapshot = BundleFixture.bundle().snapshot(analysisSource: .previewEstimate)
        snapshot.aliases = [SongAlias(oldID: "local:old", newID: "am:101", createdAt: BundleFixture.date(50))]
        let backup = StarhopBackup(snapshot: snapshot, exportedAt: BundleFixture.date(100))
        let data = try backup.encoded()
        let back = try BackupJSON.makeDecoder().decode(StarhopBackup.self, from: data)
        #expect(back == backup)
        #expect(try back.encoded() == data)
        #expect(back.snapshot.songs.count == 3)
        #expect(back.snapshot.aliases == snapshot.aliases)
    }

    @Test("Writes the app, the version and dates in epoch milliseconds")
    func fileShape() throws {
        let backup = StarhopBackup(snapshot: BundleFixture.bundle().snapshot(), exportedAt: BundleFixture.date(100))
        let object = try #require(JSONSerialization.jsonObject(with: backup.encoded()) as? [String: Any])
        #expect(object["app"] as? String == "starhop")
        #expect(object["version"] as? Int == 2)
        #expect((object["exportedAt"] as? NSNumber)?.int64Value == 1_794_774_220_000)
        let songs = try #require(object["songs"] as? [[String: Any]])
        #expect(songs.map { $0["id"] as? String } == ["am:101", "am:202", "local:abc"])
        #expect((songs[0]["addedAt"] as? NSNumber)?.int64Value == 1_794_774_120_000)
        let transitions = try #require(object["transitions"] as? [[String: Any]])
        #expect(transitions.allSatisfy { ($0["id"] as? String)?.hasPrefix("tr:") == true })
    }

    @Test("Lists are written in ID order whatever order they came in")
    func stableOrder() throws {
        var snapshot = BundleFixture.bundle().snapshot()
        let ordered = StarhopBackup(snapshot: snapshot, exportedAt: BundleFixture.date(0))
        snapshot.songs.reverse()
        snapshot.transitions.reverse()
        snapshot.ideas.reverse()
        #expect(StarhopBackup(snapshot: snapshot, exportedAt: BundleFixture.date(0)) == ordered)
    }
}

@Suite("Epoch milliseconds")
struct EpochMillisecondsTests {
    @Test("A web date survives storage to the bit")
    func exact() {
        for milliseconds in [Int64(0), 1, 999, 1_763_238_120_000, 1_763_238_120_123, 4_102_444_800_001] {
            let date = EpochMilliseconds.date(Double(milliseconds))
            #expect(EpochMilliseconds.milliseconds(date) == milliseconds)
            #expect(EpochMilliseconds.date(EpochMilliseconds.milliseconds(date)) == date)
            #expect(EpochMilliseconds.date(milliseconds) == date)
        }
    }

    @Test("Rounds to the millisecond and never traps")
    func rounding() {
        #expect(EpochMilliseconds.milliseconds(Date(timeIntervalSince1970: 1.0006)) == 1001)
        #expect(EpochMilliseconds.milliseconds(Date(timeIntervalSince1970: .nan)) == 0)
        #expect(EpochMilliseconds.milliseconds(Date(timeIntervalSince1970: .infinity)) == 0)
        #expect(EpochMilliseconds.milliseconds(Date(timeIntervalSince1970: 1e300)) == 10_000_000_000_000_000)
    }
}
