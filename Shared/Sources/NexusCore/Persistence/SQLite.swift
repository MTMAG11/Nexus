import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import SwiftToolchainCSQLite
#endif

public struct StoreError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Minimal wrapper over the system SQLite library.
final class SQLiteDB {
    private var handle: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String, readOnly: Bool = false) throws {
        let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(handle)
            throw StoreError("Could not open database: \(message)")
        }
        sqlite3_busy_timeout(handle, 3000)
    }

    deinit { sqlite3_close(handle) }

    private var lastError: StoreError {
        if sqlite3_errcode(handle) == SQLITE_FULL { return StoreError("There is no room left on this device. Nothing was changed.") }
        return StoreError("Database error: \(String(cString: sqlite3_errmsg(handle)))")
    }

    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw lastError }
    }

    /// Runs a statement binding text/blob parameters; returns rows of column blobs.
    @discardableResult
    func query(_ sql: String, _ params: [Any] = []) throws -> [[Data]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw lastError }
        defer { sqlite3_finalize(statement) }
        for (i, value) in params.enumerated() {
            let index = Int32(i + 1)
            if let text = value as? String {
                sqlite3_bind_text(statement, index, text, -1, transient)
            } else if let data = value as? Data {
                _ = data.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32(data.count), transient) }
            }
        }
        var rows: [[Data]] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw lastError }
            rows.append((0..<sqlite3_column_count(statement)).map { column in
                let bytes = sqlite3_column_blob(statement, column)
                let count = Int(sqlite3_column_bytes(statement, column))
                return bytes.map { Data(bytes: $0, count: count) } ?? Data()
            })
        }
        return rows
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func userVersion() throws -> Int {
        let row = try query("PRAGMA user_version").first?.first
        return row.flatMap { String(data: $0, encoding: .utf8) }.flatMap(Int.init) ?? 0
    }
}
