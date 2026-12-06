import Foundation
import SQLite3

public enum StoreError: Error, Equatable, LocalizedError {
    case invalidActiveGeneration
    case invalidDatabase
    case unsupportedSchema(Int)
    case database(String)
    case invalidBackup
    case passwordRequired
    case destinationExists

    public var errorDescription: String? {
        switch self {
        case .invalidActiveGeneration:
            "The active learning data could not be located. The existing data was left in place."
        case .invalidDatabase:
            "The learning database did not pass its integrity checks."
        case .unsupportedSchema(let version):
            "Learning database version \(version) is not supported by this app."
        case .database(let detail):
            "The learning database could not complete the operation (\(detail))."
        case .invalidBackup:
            "The backup could not be verified. Check its password and use an unmodified backup."
        case .passwordRequired:
            "Enter a password to protect the backup."
        case .destinationExists:
            "A file already exists at the backup destination."
        }
    }
}

enum StoreSchema {
    static let applicationID = 1_330_399_042
    static let current = 1
    static let supported = 0...current
    static let databaseName = "learning.sqlite3"
}

final class SQLiteConnection {
    enum Access {
        case create
        case existing
        case readOnly

        var flags: Int32 {
            switch self {
            case .create: SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
            case .existing: SQLITE_OPEN_READWRITE
            case .readOnly: SQLITE_OPEN_READONLY
            }
        }
    }

    private let handle: OpaquePointer

    init(url: URL, access: Access) throws {
        var opened: OpaquePointer?
        let result = sqlite3_open_v2(url.path, &opened, access.flags | SQLITE_OPEN_FULLMUTEX, nil)
        guard result == SQLITE_OK, let opened else {
            if let opened { sqlite3_close(opened) }
            throw StoreError.database("open code \(result)")
        }
        self.handle = opened
        sqlite3_busy_timeout(opened, 5_000)
        try execute("PRAGMA trusted_schema = OFF")
        try execute("PRAGMA foreign_keys = ON")
        if case .readOnly = access {
            try execute("PRAGMA query_only = ON")
        } else {
            try execute("PRAGMA synchronous = FULL")
            try execute("PRAGMA fullfsync = ON")
        }
    }

    deinit { sqlite3_close(handle) }

    func execute(_ sql: String) throws {
        let result = sqlite3_exec(handle, sql, nil, nil, nil)
        guard result == SQLITE_OK else { throw databaseError(result) }
    }

    func scalarInt(_ sql: String) throws -> Int {
        try withStatement(sql) { statement in
            let result = sqlite3_step(statement)
            guard result == SQLITE_ROW else { throw databaseError(result) }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    func schemaVersion() throws -> Int {
        guard try scalarInt("PRAGMA application_id") == StoreSchema.applicationID else {
            throw StoreError.invalidDatabase
        }
        let version = try scalarInt("PRAGMA user_version")
        guard StoreSchema.supported.contains(version) else { throw StoreError.unsupportedSchema(version) }
        return version
    }

    func checkIntegrity() throws {
        try withStatement("PRAGMA integrity_check") { statement in
            guard sqlite3_step(statement) == SQLITE_ROW,
                  let pointer = sqlite3_column_text(statement, 0),
                  String(cString: pointer) == "ok",
                  sqlite3_step(statement) == SQLITE_DONE else { throw StoreError.invalidDatabase }
        }
        try withStatement("PRAGMA foreign_key_check") { statement in
            guard sqlite3_step(statement) == SQLITE_DONE else { throw StoreError.invalidDatabase }
        }
        // The canonical schema has no triggers or views. Reject unexpected executable schema.
        guard try scalarInt("SELECT count(*) FROM sqlite_schema WHERE type IN ('trigger','view')") == 0 else {
            throw StoreError.invalidDatabase
        }
    }

    func loadState<State: Decodable>(_ type: State.Type, version: Int) throws -> State {
        let sql = version == 0 ? "SELECT snapshot FROM learning_snapshot" :
            "SELECT payload FROM app_state WHERE singleton = 1"
        let payload = try withStatement(sql) { statement in
            guard sqlite3_step(statement) == SQLITE_ROW,
                  sqlite3_column_type(statement, 0) == SQLITE_BLOB,
                  let data = sqlite3_column_blob(statement, 0) else { throw StoreError.invalidDatabase }
            let copy = Data(bytes: data, count: Int(sqlite3_column_bytes(statement, 0)))
            guard sqlite3_step(statement) == SQLITE_DONE else { throw StoreError.invalidDatabase }
            return copy
        }
        do {
            return try JSONDecoder().decode(type, from: payload)
        } catch {
            throw StoreError.invalidDatabase
        }
    }

    func write(payload: Data, statement sql: String) throws {
        try withStatement(sql) { statement in
            let bound = payload.withUnsafeBytes { bytes in
                sqlite3_bind_blob64(
                    statement, 1, bytes.baseAddress, UInt64(bytes.count),
                    unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                )
            }
            guard bound == SQLITE_OK else { throw databaseError(bound) }
            let result = sqlite3_step(statement)
            guard result == SQLITE_DONE, sqlite3_changes(handle) == 1 else { throw databaseError(result) }
        }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let value = try body()
            try execute("COMMIT")
            return value
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func createCurrentTable() throws {
        try execute("""
            CREATE TABLE app_state (
                singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                payload BLOB NOT NULL CHECK (length(payload) > 0)
            ) STRICT
            """)
    }

    func snapshot(to destination: SQLiteConnection) throws {
        guard let backup = sqlite3_backup_init(destination.handle, "main", handle, "main") else {
            throw StoreError.database("snapshot could not start")
        }
        let result = sqlite3_backup_step(backup, -1)
        let finished = sqlite3_backup_finish(backup)
        guard result == SQLITE_DONE, finished == SQLITE_OK else {
            throw StoreError.database("snapshot code \(result)/\(finished)")
        }
    }

    private func withStatement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else { throw databaseError(result) }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }

    private func databaseError(_ result: Int32) -> StoreError {
        // SQLite diagnostics can include SQL values. Keep student data out of error messages.
        .database("SQLite code \(result)")
    }
}
