import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

@Suite("Store scaffold")
struct StarhopStoreTests {
    @Test("GRDB opens a database whose SQLite reads JSON")
    func sqliteJSON() throws {
        // Refs, cues, origins and set items are JSON fields, so the schema leans on SQLite's JSON functions.
        let database = try StarhopStore.makeInMemoryDatabase()
        let mixIn = try database.read { db in
            try Double.fetchOne(db, sql: "SELECT json_extract(?, '$.mixIn')", arguments: [#"{"mixIn":16.5}"#])
        }
        #expect(mixIn == 16.5)
    }

    @Test("A Core model survives a trip through a SQLite column")
    func coreThroughSQLite() throws {
        let database = try StarhopStore.makeInMemoryDatabase()
        let transition = Transition(from: "am:1", to: "am:2", rating: 5, status: .played,
                                    createdAt: Date(timeIntervalSince1970: 1_763_164_800))
        let json = String(decoding: try JSONEncoder().encode(transition), as: UTF8.self)
        try database.write { db in
            try db.execute(sql: "CREATE TABLE scratch (id TEXT PRIMARY KEY NOT NULL, body TEXT NOT NULL)")
            try db.execute(sql: "INSERT INTO scratch (id, body) VALUES (?, ?)", arguments: [transition.id, json])
        }
        let body = try #require(try database.read { db in
            try String.fetchOne(db, sql: "SELECT body FROM scratch WHERE id = ?", arguments: ["tr:e27f621b7354603e"])
        })
        #expect(try JSONDecoder().decode(Transition.self, from: Data(body.utf8)) == transition)
    }

    @Test("Backups come from the web prototype or the native app")
    func bundleAppNames() {
        #expect(StarhopStore.bundleAppNames == ["segue", "starhop"])
    }
}
