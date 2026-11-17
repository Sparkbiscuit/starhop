import Foundation
import SQLite3

/// A SQLite database opened read-only, through the system's SQLite. Just enough for reading another app's
/// library: queries, rows, and columns by index. One thread at a time; it closes when released.
final class ReadOnlySQLite {
    struct Failure: Error, Sendable, Hashable {
        var code: Int32
        var message: String
    }

    private var handle: OpaquePointer?

    /// Opens the file at `url` with `SQLITE_OPEN_READONLY`: nothing is ever written to the database or its
    /// WAL. (SQLite may still create a `-shm` index beside a WAL database, so open a copy, never the live
    /// file another app has open.)
    init(url: URL) throws(Failure) {
        var opened: OpaquePointer?
        let code = sqlite3_open_v2(url.path, &opened, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        guard code == SQLITE_OK, let opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "can't open"
            sqlite3_close_v2(opened)
            throw Failure(code: code, message: message)
        }
        handle = opened
        sqlite3_busy_timeout(opened, 2000)
    }

    deinit {
        sqlite3_close_v2(handle)
    }

    /// Runs `sql` with `arguments` bound in order, calling `body` for each row.
    func forEachRow(_ sql: String, _ arguments: [String] = [], _ body: (Row) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw failure()
        }
        defer { sqlite3_finalize(statement) }
        for (index, argument) in arguments.enumerated() {
            guard sqlite3_bind_text(statement, Int32(index + 1), argument, -1, Self.transient) == SQLITE_OK else {
                throw failure()
            }
        }
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return }
            guard code == SQLITE_ROW else { throw failure() }
            try body(Row(statement: statement))
        }
    }

    /// Every row's columns, read with `transform`.
    func rows<T>(_ sql: String, _ arguments: [String] = [], _ transform: (Row) throws -> T) throws -> [T] {
        var rows: [T] = []
        try forEachRow(sql, arguments) { rows.append(try transform($0)) }
        return rows
    }

    /// The names of `table`'s columns; empty when there's no such table.
    func columns(of table: String) throws -> Set<String> {
        let quoted = "\"" + table.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        return Set(try rows("PRAGMA table_info(\(quoted))") { $0.text(1) }.compactMap(\.self))
    }

    private func failure() -> Failure {
        Failure(code: sqlite3_errcode(handle), message: String(cString: sqlite3_errmsg(handle)))
    }

    /// `SQLITE_TRANSIENT`: SQLite copies a bound value before the call returns.
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    /// A row, valid only inside the callback that receives it.
    struct Row {
        let statement: OpaquePointer

        func isNull(_ column: Int32) -> Bool {
            sqlite3_column_type(statement, column) == SQLITE_NULL
        }

        /// Text, or any other value as SQLite writes it as text; nil for NULL.
        func text(_ column: Int32) -> String? {
            guard !isNull(column), let pointer = sqlite3_column_text(statement, column) else { return nil }
            return String(cString: pointer)
        }

        func double(_ column: Int32) -> Double? {
            isNull(column) ? nil : sqlite3_column_double(statement, column)
        }

        func integer(_ column: Int32) -> Int? {
            isNull(column) ? nil : Int(sqlite3_column_int64(statement, column))
        }

        func blob(_ column: Int32) -> Data? {
            guard !isNull(column) else { return nil }
            let count = Int(sqlite3_column_bytes(statement, column))
            guard count > 0, let pointer = sqlite3_column_blob(statement, column) else { return Data() }
            return Data(bytes: pointer, count: count)
        }
    }
}
