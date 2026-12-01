#if DEBUG
import CloudKit
import Foundation
import GRDB
import StarhopCore
import StarhopStore

/// The two-device iCloud sync soak's driver (docs/plans/sync.md, The soak), Debug builds only.
///
/// `-StarhopSoak <step>` runs one step on this device, then quits, so a script on the Mac can drive the
/// iPhone (`devicectl device process launch --console`) and the Mac (the Debug build's executable) in turn,
/// with nobody tapping. Always with `-StarhopScratch YES`: the soak only ever edits the scratch library.
/// `-StarhopSyncOff YES` is "offline": the edits wait in `syncPending`, and the next launch with sync on
/// sends them. `-StarhopSoakRun <tag>` names the run (default r1), so a run can start again on fresh
/// records without touching iCloud.
///
/// Each step:
/// 1. with sync on, waits for the engine, then for its own first fetch (25 seconds; then it fetches);
/// 2. makes its edits through `LibraryEditor` and its `EditStep`s, the calls the screens make;
/// 3. with sync on, waits until nothing is pending (45 seconds for the engine to send by itself; then it
///    sends), fetches once more, and waits again;
/// 4. writes a JSON snapshot of the soak's records to stdout (one line, `SOAK-JSON {...}`) and to
///    `Documents/soak/<run>-<step>-<device>.json` in the app's container, and quits.
///
/// The steps, by soak line (the soak's transition is the one line 1 jots, between two new songs):
/// - `seed`: 24 songs and 12 transitions, the same on every device (both run it with sync off).
/// - `hello`: an idea naming this device, to see records cross. `check`: no edits, just sync and look.
/// - `set`: the soak set, songs 1 to 6.
/// - `1`: jot the soak transition between two new songs.
/// - `2`: rate it 3 and write a note. `3p`: technique Echo and a note line. `3m`: 16 bars and a note line.
/// - `4p`: rate it 2. `4m`: rate it 4.
/// - `5p`: delete it. `5m`: change its notes.
/// - `6m`: rate it 5. `6p`: delete it.
/// - `7p`: delete song 3 (in the set, with transitions), sync, snapshot, wait for the go file, undo.
/// - `8p`: move the set's first song to the end. `8m`: move its last song to the front.
/// - `9scan`: list djay songs Import from djay would bring (nothing saved). `9m`: Import from djay.
///   `9p`: add the catalog song `-StarhopSoakCatalogID <id>` from Apple Music.
/// - `10p`: switch the key notation.
/// - `11p`: jot three transitions between seed songs.
/// - `12m`: delete songs 5 to 24 at once, sync, snapshot, wait for the go file, undo.
///
/// The go file is `Documents/soak/continue-<run>-<step>` in the container (20 minutes at most).
@MainActor
enum SoakDriver {
    static let step = DebugFlags.string("StarhopSoak")
    static var isActive: Bool { step != nil }
    static let runTag = DebugFlags.string("StarhopSoakRun") ?? "r1"
    #if os(iOS)
    static let device = "phone"
    #else
    static let device = "mac"
    #endif

    // MARK: - The soak's records

    static func songID(_ number: Int) -> String {
        "local:soak-\(runTag)-" + String(format: "%02d", number)
    }

    static var jotFrom: String { "local:soak-\(runTag)-j1" }
    static var jotTo: String { "local:soak-\(runTag)-j2" }
    static var transitionID: String { TransitionID.make(from: jotFrom, to: jotTo, kind: .transition) }
    static var setName: String { "Soak Set \(runTag)" }
    /// Every seed row's date, so both devices' seeds are the same records, field for field.
    static let seedDate = Date(timeIntervalSince1970: 1_790_000_000)

    // MARK: - Running a step

    private static var log: [String] = []
    private static let started = Date()

    private static func say(_ line: String) {
        let stamped = String(format: "%6.1fs ", Date().timeIntervalSince(started)) + line
        log.append(stamped)
        print("SOAK \(stamped)")
        fflush(stdout)
    }

    static func run(library: LibraryModel) async {
        guard let step else { return }
        await library.open()
        guard let database = library.database else {
            say("the library didn't open")
            await finish(database: nil, engine: nil, phase: "final")
            return
        }
        say("step \(step) run \(runTag) on the \(device); sync \(describe(SyncModel.shared.decision))")
        let engine = await startSync()
        if let engine { await settle(engine, database) }

        var afterHold: (() throws -> Void)?
        do {
            afterHold = try await perform(step, database)
        } catch {
            say("step failed: \(error)")
        }
        if let engine { await settle(engine, database) }

        if let afterHold {
            await snapshot(database: database, engine: engine, phase: "a")
            await waitForGo()
            do {
                try afterHold()
                say("undone")
            } catch {
                say("undo failed: \(error)")
            }
            if let engine { await settle(engine, database) }
        }
        await finish(database: database, engine: engine, phase: afterHold == nil ? "final" : "b")
    }

    /// Waits for the engine (sync on) and its first fetch.
    private static func startSync() async -> CloudSyncEngine? {
        let sync = SyncModel.shared
        guard sync.isEnabled else {
            say("sync is off on this launch")
            return nil
        }
        let deadline = Date().addingTimeInterval(40)
        while sync.debugEngine == nil, !sync.debugStartFailed, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard let engine = sync.debugEngine else {
            say("the engine didn't start (failed: \(sync.debugStartFailed), error: \(sync.lastError ?? "none"))")
            return nil
        }
        say("engine started")
        let fetchDeadline = Date().addingTimeInterval(25)
        while engine.count(of: "didFetchChanges") == 0, Date() < fetchDeadline {
            try? await Task.sleep(for: .milliseconds(250))
        }
        if engine.count(of: "didFetchChanges") > 0 {
            say("the launch fetched")
        } else {
            say("no fetch by itself in 25s: fetching")
            do { try await engine.fetchChanges() } catch { say("fetch failed: \(error)") }
        }
        return engine
    }

    /// Waits until nothing is pending: the engine's own sends first, then an explicit one. Then fetches once
    /// more, so the snapshot has what the other device and any merge left, and waits again.
    private static func settle(_ engine: CloudSyncEngine, _ database: StarhopDatabase) async {
        if await waitForNothingPending(database, seconds: 45) {
            say("nothing pending")
        } else {
            say("still \(pending(database)) pending after 45s: sending")
            do { try await engine.sendChanges() } catch { say("send failed: \(error)") }
            if await waitForNothingPending(database, seconds: 30) {
                say("nothing pending after sending")
            } else {
                say("still \(pending(database)) pending after sending")
            }
        }
        do { try await engine.fetchChanges() } catch { say("fetch failed: \(error)") }
        if pending(database) > 0 {
            say("\(pending(database)) pending after the fetch")
            if !(await waitForNothingPending(database, seconds: 45)) {
                do { try await engine.sendChanges() } catch { say("send failed: \(error)") }
                _ = await waitForNothingPending(database, seconds: 30)
            }
            say("\(pending(database)) pending at the end")
        }
    }

    private static func pending(_ database: StarhopDatabase) -> Int {
        (try? database.sync.pendingCount()) ?? -1
    }

    private static func waitForNothingPending(_ database: StarhopDatabase, seconds: Double) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if pending(database) == 0 { return true }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return pending(database) == 0
    }

    private static var soakFolder: URL {
        URL.documentsDirectory.appending(path: "soak", directoryHint: .isDirectory)
    }

    private static func waitForGo() async {
        let go = soakFolder.appending(path: "continue-\(runTag)-\(step ?? "")")
        say("SOAK-HOLD waiting for \(go.path)")
        // The Mac app's container is closed to the shell, so a hold there runs on a clock: -StarhopSoakHold.
        let deadline = Date().addingTimeInterval(DebugFlags.double("StarhopSoakHold") ?? 20 * 60)
        while !FileManager.default.fileExists(atPath: go.path), Date() < deadline {
            try? await Task.sleep(for: .seconds(1))
        }
        say(FileManager.default.fileExists(atPath: go.path) ? "go" : "no go file in 20 minutes: going on")
    }

    // MARK: - The steps

    /// Makes the step's edits. Returns the undo to run after the hold, for the steps that have one.
    private static func perform(_ step: String, _ database: StarhopDatabase) async throws -> (() throws -> Void)? {
        let editor = database.editor
        switch step {
        case "check":
            break
        case "watch":
            // Stays open, with no fetch of its own, so only a push brings the other device's changes.
            guard let engine = SyncModel.shared.debugEngine else {
                say("no engine to watch with")
                break
            }
            let seconds = DebugFlags.double("StarhopSoakWatch") ?? 90
            let before = engine.count(of: "fetchedRecordZoneChanges")
            say("watching for \(Int(seconds))s")
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                try? await Task.sleep(for: .seconds(1))
                if engine.count(of: "fetchedRecordZoneChanges") > before {
                    say("a fetch brought records (a push?)")
                    try? await Task.sleep(for: .seconds(3))
                    break
                }
            }
            say("fetches with records while watching: \(engine.count(of: "fetchedRecordZoneChanges") - before)")
        case "recent":
            // Read-only: every record in the zone changed after -StarhopSoakSince (ISO 8601), oldest first.
            let since = DebugFlags.string("StarhopSoakSince").flatMap { try? Date($0, strategy: .iso8601) } ?? .distantPast
            let zone = CKRecordZone.ID(zoneName: CloudSyncEngine.zoneName, ownerName: CKCurrentUserDefaultName)
            let database = CKContainer(identifier: CloudSyncEngine.defaultContainerIdentifier).privateCloudDatabase
            var token: CKServerChangeToken?
            var more = true
            var recent: [CKRecord] = []
            var total = 0
            while more {
                let page = try await database.recordZoneChanges(inZoneWith: zone, since: token)
                for (_, result) in page.modificationResultsByID {
                    guard let record = try? result.get().record else { continue }
                    total += 1
                    let before = DebugFlags.string("StarhopSoakCreatedBefore").flatMap { try? Date($0, strategy: .iso8601) }
                    if let before { if let created = record.creationDate, created < before { recent.append(record) } } else if let modified = record.modificationDate, modified > since { recent.append(record) }
                }
                token = page.changeToken
                more = page.moreComing
            }
            say("\(total) records in the zone, \(recent.count) changed since \(since)")
            for record in recent.sorted(by: { ($0.modificationDate ?? .distantPast) < ($1.modificationDate ?? .distantPast) }) {
                let keys = ["updatedAt", "artworkURL", "previewURL", "energy", "analysis", "deletedAt"].filter { record[$0] != nil }
                say("recent \(record.modificationDate.map { "\($0)" } ?? "-") \(record.recordType) \(record.recordID.recordName) created \(record.creationDate.map { "\($0)" } ?? "-") has \(keys) updatedAt=\(String(describing: record["updatedAt"] as Any))")
            }
        case "dbinfo":
            // Read-only: this library's newest edits and its sync bookkeeping.
            let lines: [String] = try await database.reader.read { db in
                var lines: [String] = []
                let account = try String.fetchOne(db, sql: "SELECT substr(accountID, 1, 10) FROM syncState") ?? "none"
                let state = try Int.fetchOne(db, sql: "SELECT length(engineState) FROM syncState") ?? 0
                let pending = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncPending") ?? -1
                let records = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncRecord WHERE systemFields IS NOT NULL") ?? -1
                lines.append("dbinfo account=\(account) engineState=\(state) bytes pending=\(pending) recordsKnownOnServer=\(records)")
                for row in try Row.fetchAll(db, sql: "SELECT id, title, updatedAt, artworkURL IS NOT NULL AS art FROM song ORDER BY updatedAt DESC LIMIT 8") {
                    let updated: Int64 = row["updatedAt"]
                    lines.append("dbinfo newest song \(row["id"] as String) \(row["title"] as String) updated \(Date(timeIntervalSince1970: Double(updated) / 1000)) art=\(row["art"] as Bool)")
                }
                return lines
            }
            for line in lines { say(line) }
        case "records":
            // The server's copies of -StarhopSoakRecords name,name,...: when each changed, and its fields.
            let names = (DebugFlags.string("StarhopSoakRecords") ?? "").split(separator: ",").map(String.init)
            let zone = CKRecordZone.ID(zoneName: CloudSyncEngine.zoneName, ownerName: CKCurrentUserDefaultName)
            let database = CKContainer(identifier: CloudSyncEngine.defaultContainerIdentifier).privateCloudDatabase
            let results = try await database.records(for: names.map { CKRecord.ID(recordName: $0, zoneID: zone) })
            for (id, result) in results {
                switch result {
                case let .success(record):
                    let fields = record.allKeys().sorted().map { key in
                        "\(key)=\(String(describing: record[key] as Any).prefix(80))"
                    }
                    say("record \(id.recordName) created \(record.creationDate.map { "\($0)" } ?? "-") modified \(record.modificationDate.map { "\($0)" } ?? "-"): \(fields.joined(separator: " | "))")
                case let .failure(error):
                    say("record \(id.recordName): \(error)")
                }
            }
        case "probe":
            guard let engine = SyncModel.shared.debugEngine else {
                say("no engine to probe")
                break
            }
            for line in await engine.probe() { say("probe: \(line)") }
        case "hello":
            let idea = try editor.createIdea(text: "Soak \(runTag): hello from the \(device), \(Date().formatted(.iso8601))")
            say("idea \(idea.id)")
        case "seed":
            try seed(editor)
        case "set":
            let set = try editor.createSetlist(name: setName, kind: .set, songIDs: (1...6).map(songID))
            say("set \(set.id)")
        case "1":
            let one = Song(id: jotFrom, title: "Soak \(runTag) Jot One", artist: "Soak")
            let two = Song(id: jotTo, title: "Soak \(runTag) Jot Two", artist: "Soak")
            // As Jot saves: the new songs, then the transition, an unrated idea.
            let added = try editor.addSongs([one, two])
            let from = added.songIDs[one.id] ?? one.id, to = added.songIDs[two.id] ?? two.id
            let details = Transition(from: from, to: to, notes: "", status: .idea, source: .manual)
            let saved = try editor.saveTransition(from: from, to: to, kind: .transition, filling: details)
            say("jotted \(saved.transition.id) from \(from) to \(to)")
        case "2":
            try rate(3, editor)
            try editor.editTransition(id: transitionID) { $0.notes = "Mac note" }
        case "3p":
            try editor.editTransition(id: transitionID) { $0.technique = .echo }
            try addNoteLine("Phone line", editor)
        case "3m":
            try editor.editTransition(id: transitionID) { $0.bars = 16 }
            try addNoteLine("Mac line", editor)
        case "4p":
            try rate(2, editor)
        case "4m":
            try rate(4, editor)
        case "5p", "6p":
            let undo = try editor.perform(.deleteTransition(id: transitionID))
            say(undo == nil ? "nothing to delete" : "deleted the transition")
        case "5m":
            try editor.editTransition(id: transitionID) { $0.notes = "Mac notes after the delete" }
        case "6m":
            try rate(5, editor)
        case "7p":
            guard let undo = try editor.perform(.deleteSongs(ids: [songID(3)])) else {
                say("song 3 wasn't there to delete")
                return nil
            }
            say("deleted song 3")
            return { _ = try editor.perform(undo) }
        case "8p", "8m":
            guard let set = try database.setlists.all().first(where: { $0.name == setName }), set.items.count > 1 else {
                say("no soak set with two songs")
                return nil
            }
            // As the set page's drag does: one slot to a new index.
            let move: EditStep = step == "8p"
                ? .moveSlot(setlistID: set.id, itemID: set.items[0].itemID, index: set.items.count - 1)
                : .moveSlot(setlistID: set.id, itemID: set.items[set.items.count - 1].itemID, index: 0)
            try editor.perform(move)
            say("moved; order now \(try database.setlists.setlist(id: set.id)?.songIDs.map(short) ?? [])")
        case "9scan":
            try await scanDjay()
        case "9m":
            #if os(macOS)
            switch await DjayImport.run(into: database) {
            case let .success(report): say("imported from djay: \(report.summary.songs)")
            case let .failure(failure): say("djay import failed: \(failure)")
            }
            #else
            say("9m runs on the Mac")
            #endif
        case "9p":
            try await addFromAppleMusic(editor)
        case "addsong", "9bp", "9bm":
            // The same catalog song added on each device with different details: -StarhopSoakSongID,
            // -StarhopSoakTitle, -StarhopSoakArtist, and -StarhopSoakArtwork (as Apple Music's) or
            // -StarhopSoakBPM (as djay's, with a djay title ID).
            guard let id = DebugFlags.string("StarhopSoakSongID"), let title = DebugFlags.string("StarhopSoakTitle") else {
                say("addsong needs -StarhopSoakSongID and -StarhopSoakTitle")
                break
            }
            let bpm = DebugFlags.double("StarhopSoakBPM").map { ResolvedValue(value: $0, source: .djay, confidence: 1, date: Date()) }
            let song = Song(
                id: id, title: title, artist: DebugFlags.string("StarhopSoakArtist") ?? "Soak",
                appleMusicId: SongID.value(of: id), artworkURL: DebugFlags.string("StarhopSoakArtwork"),
                refs: SongRefs(djayTitleID: bpm == nil ? nil : "soak-djay-\(runTag)"), bpm: bpm
            )
            let added = try editor.addSongs([song])
            say("added \(id): artwork \(song.artworkURL != nil), bpm \(bpm?.value ?? 0); landed \(added.songIDs)")
        case "10p":
            var settings = try database.settings.settings()
            settings.keyNotation = settings.keyNotation == .musical ? .openKey : .musical
            try database.settings.save(settings)
            say("key notation now \(settings.keyNotation.rawValue)")
        case "11p":
            for (from, to) in [(14, 16), (16, 18), (18, 20)] {
                let details = Transition(from: songID(from), to: songID(to), status: .idea, source: .manual)
                let saved = try editor.saveTransition(from: songID(from), to: songID(to), kind: .transition, filling: details)
                say("jotted \(saved.transition.id)")
            }
        case "12m":
            guard let undo = try editor.perform(.deleteSongs(ids: (5...24).map(songID))) else {
                say("songs 5 to 24 weren't there to delete")
                return nil
            }
            say("deleted songs 5 to 24")
            return { _ = try editor.perform(undo) }
        default:
            say("unknown step \(step)")
        }
        return nil
    }

    /// As the rating star does (`LibraryActions.setRating`): rating an idea makes it Tested.
    private static func rate(_ rating: Int, _ editor: LibraryEditor) throws {
        let step = try editor.editTransition(id: transitionID) { transition in
            transition.rating = Rating(rating)
            if transition.rating > .unrated, transition.status == .idea { transition.status = .tested }
        }
        say(step == nil ? "rating \(rating): no live transition or no change" : "rated \(rating)")
    }

    private static func addNoteLine(_ line: String, _ editor: LibraryEditor) throws {
        try editor.editTransition(id: transitionID) { transition in
            transition.notes = transition.notes.isEmpty ? line : transition.notes + "\n" + line
        }
    }

    private static func seed(_ editor: LibraryEditor) throws {
        let songs = (1...24).map { number in
            Song(
                id: songID(number), title: "Soak \(runTag) Song \(number)", artist: "Soak Artist \(number % 5)",
                album: "Soak", durationMs: 180_000 + number * 1_000,
                bpm: ResolvedValue(value: Double(118 + number) + 0.5, source: .djay, confidence: 1, date: seedDate),
                key: ResolvedValue(
                    value: MusicalKey(tonic: number % 12, mode: number.isMultiple(of: 2) ? .major : .minor),
                    source: .djay, confidence: 0.9, date: seedDate
                ),
                energy: ResolvedValue(value: number % 10 + 1, source: .djay, confidence: 0.8, date: seedDate),
                tags: ["soak"], addedAt: seedDate, updatedAt: seedDate
            )
        }
        let added = try editor.addSongs(songs, at: seedDate)
        say("seeded \(added.songIDs.count) songs")
        for number in 1...12 {
            let details = Transition(
                from: songID(number), to: songID(number + 1), rating: Rating(number % 6), technique: .blend,
                bars: 8 * (number % 4 + 1), outAt: 30.25 * Double(number), notes: "Seed note \(number)",
                status: .tested, source: .manual, createdAt: seedDate, updatedAt: seedDate
            )
            try editor.saveTransition(from: songID(number), to: songID(number + 1), kind: .transition, filling: details, at: seedDate)
        }
        say("seeded 12 transitions")
    }

    #if os(macOS)
    /// djay songs Import from djay would bring that have an Apple Music ID and a BPM, read into a database
    /// in memory: candidates for line 9.
    private static func scanDjay() async throws {
        let scratch = try StarhopDatabase.inMemory()
        switch await DjayImport.run(into: scratch) {
        case let .success(report):
            say("djay would bring \(report.summary.songs)")
            let songs = try scratch.songs.songs().filter { $0.id.hasPrefix("am:") && $0.bpm?.source == .djay }
            say("\(songs.count) with an Apple Music ID and djay's BPM")
            for song in songs.prefix(15) {
                say("candidate \(song.id) | \(song.title) | \(song.artist) | bpm \(song.bpm?.value ?? 0) | artwork \(song.artworkURL != nil)")
            }
            // Same title and artist under two IDs in djay's own songs, with no iCloud involved.
            let groups = Dictionary(grouping: try scratch.songs.songs()) { "\($0.title.lowercased()) / \($0.artist.lowercased())" }
            for (key, group) in groups where group.count > 1 {
                say("djay alone has \(key) x\(group.count): \(group.map { "\($0.id) isrc=\($0.isrc ?? "-") djay=\($0.refs.djayTitleID ?? "-")" })")
            }
        case let .failure(failure):
            say("djay scan failed: \(failure)")
        }
    }
    #else
    private static func scanDjay() async throws {
        say("9scan runs on the Mac")
    }
    #endif

    #if os(iOS)
    /// Add from Apple Music, as the Library's search does: the catalog song, made a library song.
    private static func addFromAppleMusic(_ editor: LibraryEditor) async throws {
        guard let catalogID = DebugFlags.string("StarhopSoakCatalogID") else {
            say("9p needs -StarhopSoakCatalogID")
            return
        }
        let lookup = await MusicKitCatalog.lookUp(ids: [catalogID])
        let song: Song
        if let candidate = lookup.found.first {
            song = Song(candidate: candidate, origin: SongOrigin(kind: .search, raw: "soak"))
        } else if let title = DebugFlags.string("StarhopSoakTitle"), let artist = DebugFlags.string("StarhopSoakArtist") {
            // MusicKit isn't authorized for this build and nobody can tap Allow: the catalog's public details,
            // passed in, the fields a catalog match fills.
            say("Apple Music refused (\(String(describing: lookup.error))): using the catalog details passed in")
            song = Song(
                id: SongID.appleMusic(catalogID), title: title, artist: artist, album: DebugFlags.string("StarhopSoakAlbum") ?? "",
                appleMusicId: catalogID, artworkURL: DebugFlags.string("StarhopSoakArtwork"),
                previewURL: DebugFlags.string("StarhopSoakPreview"), origin: SongOrigin(kind: .search, raw: "soak")
            )
        } else {
            say("Apple Music didn't find \(catalogID): failed \(lookup.failedIDs), error \(String(describing: lookup.error))")
            return
        }
        let added = try editor.addSongs([song])
        say("added \(song.id) \(song.title), artwork \(song.artworkURL != nil); landed \(added.songIDs)")
    }
    #else
    private static func addFromAppleMusic(_ editor: LibraryEditor) async throws {
        say("9p runs on the phone")
    }
    #endif

    // MARK: - The snapshot

    /// The launch's decision in words: "start", or "off: " and why (`SyncLaunch.OffReason.why`).
    static func describe(_ decision: SyncLaunch.Decision) -> String {
        switch decision {
        case .start: "start"
        case let .off(reason): "off: \(reason.why)"
        }
    }

    private struct Snapshot: Encodable {
        struct SongRow: Encodable {
            var id: String
            var title: String
            var artist: String
            var bpm: Double?
            var bpmSource: String?
            var artwork: Bool
            var deleted: Bool
        }

        struct TransitionRow: Encodable {
            var id: String
            var from: String
            var to: String
            var rating: Int
            var technique: String?
            var bars: Int?
            var notes: String
            var status: String
            var deleted: Bool
            var updatedAt: Int64
        }

        struct SetRow: Encodable {
            var id: String
            var name: String
            var songs: [String]
            var deleted: Bool
        }

        var device: String
        var step: String
        var phase: String
        var run: String
        var at: String
        var decision: String
        var display: String
        var status: String
        var pending: Int
        var lastError: String?
        var log: [String]
        var journal: [String]
        var liveSongs: Int
        var liveTransitions: Int
        var liveSets: Int
        var liveIdeas: Int
        var soakSongsLive: Int
        var soakSongsDeleted: [String]
        var transitions: [TransitionRow]
        var sets: [SetRow]
        var ideas: [String]
        var keyNotation: String
        var duplicateTitles: [String]
        var catalogSong: SongRow?
    }

    static func short(_ id: String) -> String {
        id.replacingOccurrences(of: "local:soak-\(runTag)-", with: "")
    }

    private static func snapshot(database: StarhopDatabase?, engine: CloudSyncEngine?, phase: String) async {
        let sync = SyncModel.shared
        await sync.refresh()
        var status = "none"
        var lastError = sync.lastError
        if let engine {
            status = (try? await engine.coordinator.status).map { String(describing: $0) } ?? "unreadable"
            if let error = await engine.coordinator.lastError { lastError = error }
        }
        var snapshot = Snapshot(
            device: device, step: step ?? "", phase: phase, run: runTag, at: Date().formatted(.iso8601),
            decision: describe(sync.decision), display: String(describing: sync.display), status: status,
            pending: -1, lastError: lastError, log: log, journal: engine?.journal.suffix(80).map { $0 } ?? [],
            liveSongs: 0, liveTransitions: 0, liveSets: 0, liveIdeas: 0, soakSongsLive: 0, soakSongsDeleted: [],
            transitions: [], sets: [], ideas: [], keyNotation: "", duplicateTitles: [], catalogSong: nil
        )
        if let database {
            do {
                try read(database, into: &snapshot)
            } catch {
                snapshot.log.append("snapshot failed: \(error)")
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return }
        print("SOAK-JSON " + String(decoding: data, as: UTF8.self))
        let folder = soakFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "\(runTag)-\(step ?? "")-\(device)-\(phase).json")
        try? data.write(to: file)
        print("SOAK-FILE \(file.path)")
        fflush(stdout)
    }

    private static func read(_ database: StarhopDatabase, into snapshot: inout Snapshot) throws {
        let prefix = "local:soak-\(runTag)-%"
        let catalogID = DebugFlags.string("StarhopSoakCatalogID")
        try database.reader.read { db in
            snapshot.pending = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM syncPending") ?? -1
            snapshot.liveSongs = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM song WHERE deletedAt IS NULL") ?? -1
            snapshot.liveTransitions = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \"transition\" WHERE deletedAt IS NULL") ?? -1
            snapshot.liveSets = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM setlist WHERE deletedAt IS NULL") ?? -1
            snapshot.liveIdeas = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM idea WHERE deletedAt IS NULL") ?? -1
            snapshot.soakSongsLive = try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM song WHERE id LIKE ? AND deletedAt IS NULL", arguments: [prefix]
            ) ?? -1
            snapshot.soakSongsDeleted = try String.fetchAll(
                db, sql: "SELECT id FROM song WHERE id LIKE ? AND deletedAt IS NOT NULL ORDER BY id", arguments: [prefix]
            ).map(short)
            snapshot.transitions = try Row.fetchAll(db, sql: """
                SELECT id, "from", "to", rating, technique, bars, notes, status, deletedAt, updatedAt FROM "transition"
                WHERE "from" LIKE ? OR "to" LIKE ? ORDER BY "from", "to"
                """, arguments: [prefix, prefix]).map { row in
                Snapshot.TransitionRow(
                    id: row["id"], from: short(row["from"]), to: short(row["to"]), rating: row["rating"],
                    technique: row["technique"], bars: row["bars"], notes: row["notes"], status: row["status"],
                    deleted: row["deletedAt"] as Int64? != nil, updatedAt: row["updatedAt"]
                )
            }
            snapshot.sets = try Row.fetchAll(
                db, sql: "SELECT id, name, items, deletedAt FROM setlist WHERE name LIKE ? ORDER BY name",
                arguments: ["Soak Set \(runTag)%"]
            ).map { row in
                let items: String = row["items"]
                let decoded = (try? JSONSerialization.jsonObject(with: Data(items.utf8))) as? [[String: Any]] ?? []
                return Snapshot.SetRow(
                    id: row["id"], name: row["name"], songs: decoded.compactMap { ($0["songID"] as? String).map(short) },
                    deleted: row["deletedAt"] as Int64? != nil
                )
            }
            snapshot.ideas = try String.fetchAll(
                db, sql: "SELECT text FROM idea WHERE text LIKE ? AND deletedAt IS NULL ORDER BY text",
                arguments: ["Soak \(runTag):%"]
            )
            snapshot.duplicateTitles = try String.fetchAll(db, sql: """
                SELECT title || ' / ' || artist || ' x' || COUNT(*) || ' [' || group_concat(id || ' isrc=' || COALESCE(isrc, '-') || ' added=' || addedAt, '; ') || ']' FROM song WHERE deletedAt IS NULL
                GROUP BY lower(title), lower(artist) HAVING COUNT(*) > 1
                """)
        }
        snapshot.keyNotation = try database.settings.settings().keyNotation.rawValue
        if let catalogID {
            let rows = try database.reader.read { db in
                try Row.fetchAll(db, sql: "SELECT id FROM song WHERE id = ? OR appleMusicId = ?", arguments: ["am:" + catalogID, catalogID])
            }
            if let id: String = rows.first?["id"], let song = try database.songs.song(id: id) {
                snapshot.catalogSong = Snapshot.SongRow(
                    id: song.id, title: song.title, artist: song.artist, bpm: song.bpm?.value,
                    bpmSource: song.bpm?.source.rawValue, artwork: song.artworkURL != nil, deleted: song.deletedAt != nil
                )
            }
            snapshot.log.append("songs with that catalog ID: \(rows.count)")
        }
    }

    private static func finish(database: StarhopDatabase?, engine: CloudSyncEngine?, phase: String) async {
        await snapshot(database: database, engine: engine, phase: phase)
        say("done; quitting")
        fflush(stdout)
        try? await Task.sleep(for: .milliseconds(300))
        exit(0)
    }
}
#endif
