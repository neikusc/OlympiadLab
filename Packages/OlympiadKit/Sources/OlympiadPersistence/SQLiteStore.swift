import Darwin
import Foundation
import OlympiadCore

/// A single durable application state. Mutations are serialized across actors and processes.
/// Historical content and its immutable asset bytes belong to the state, never the app bundle.
public actor SQLiteStore<State: Codable & Sendable>: LearningTransactions {
    private let layout: StoreLayout

    /// Qualify the version-zero migration with synthetic data in a newly owned scratch store.
    /// The caller supplies an existing scratch parent directory, never a live database location.
    public static func rehearseMigration(in workspace: URL, sample: State) async throws -> State {
        try await Task.detached {
            let resources = try workspace.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard resources.isDirectory == true, resources.isSymbolicLink != true else {
                throw StoreError.database("migration rehearsal requires a local scratch directory")
            }
            let scratch = workspace.appendingPathComponent("migration-rehearsal-\(UUID().uuidString)", isDirectory: true)
            guard Darwin.mkdir(scratch.path, mode_t(0o700)) == 0 else {
                throw StoreError.database("could not create migration rehearsal directory")
            }

            do {
                let layout = StoreLayout(root: scratch)
                try layout.withLock {
                    let (identifier, generation) = try layout.makeGeneration()
                    let file = generation.appendingPathComponent(StoreSchema.databaseName)
                    let connection = try SQLiteConnection(url: file, access: .create)
                    try connection.transaction {
                        try connection.execute("PRAGMA application_id = \(StoreSchema.applicationID)")
                        try connection.execute("CREATE TABLE learning_snapshot (snapshot BLOB NOT NULL)")
                        try connection.write(
                            payload: JSONEncoder().encode(sample),
                            statement: "INSERT INTO learning_snapshot VALUES (?)"
                        )
                    }
                    guard try layout.validate(file, as: State.self) == 0 else {
                        throw StoreError.invalidDatabase
                    }
                    try layout.publish(GenerationMarker(current: identifier, previous: nil))
                }

                let migrated = try Self(root: scratch, initial: sample)
                let recoveredSample = try await migrated.read()
                try FileManager.default.removeItem(at: scratch)
                return recoveredSample
            } catch {
                try? FileManager.default.removeItem(at: scratch)
                throw error
            }
        }.value
    }

    public init(root: URL, initial: State) throws {
        let layout = StoreLayout(root: root)
        try StoreLayout.ensurePrivateDirectory(root)
        try layout.withLock {
            if !layout.hasMarker {
                // An absent marker only means first launch when no generation has ever existed.
                guard !layout.hasPriorData else { throw StoreError.invalidActiveGeneration }
                try layout.initialize(initial)
            } else {
                let marker = try layout.readMarker()
                let database = try layout.database(marker.current)
                let version = try layout.validate(database, as: State.self)
                if version < StoreSchema.current {
                    try layout.upgrade(from: marker, database: database, version: version, as: State.self)
                }
            }
            layout.cleanInterruptedExports()
        }
        self.layout = layout
    }

    public func read() throws -> State {
        try layout.withLock {
            let connection = try layout.openActive(access: .readOnly)
            let version = try connection.schemaVersion()
            return try connection.loadState(State.self, version: version)
        }
    }

    /// Return only after the mutation and its complete snapshot have committed.
    /// If the closure throws, no part of the mutation is written.
    @discardableResult
    public func update<Result: Sendable>(
        _ change: @Sendable (inout State) throws -> Result
    ) throws -> Result {
        try layout.withLock {
            let connection = try layout.openActive(access: .existing)
            return try connection.transaction {
                let version = try connection.schemaVersion()
                guard version == StoreSchema.current else { throw StoreError.unsupportedSchema(version) }
                var state = try connection.loadState(State.self, version: version)
                let result = try change(&state)
                try connection.write(
                    payload: JSONEncoder().encode(state),
                    statement: "UPDATE app_state SET payload = ? WHERE singleton = 1"
                )
                return result
            }
        }
    }

    public func exportBackup(to destination: URL, password: String) throws {
        try layout.withLock {
            guard !FileManager.default.fileExists(atPath: destination.path) else {
                throw StoreError.destinationExists
            }
            let origin = try layout.database(layout.readMarker().current)
            let package = try layout.makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: package) }
            _ = try layout.createVerifiedPackage(from: origin, to: package, as: State.self)

            // Only encrypted bytes leave the protected store. Publish after the output is complete.
            let temporary = destination.deletingLastPathComponent()
                .appendingPathComponent(".olympiad-backup-\(UUID().uuidString).tmp")
            defer { try? FileManager.default.removeItem(at: temporary) }
            try RecoveryPackage.encrypt(package, into: temporary, password: password)
            try FileManager.default.moveItem(at: temporary, to: destination)
        }
    }

    /// The caller verifies parent authorization and obtains confirmation in the app.
    /// The closure runs after password, database and integrity verification, before activation.
    public func restoreBackup(
        from source: URL,
        password: String,
        beforeActivation: @Sendable (State) throws -> Void
    ) throws -> State {
        try layout.withLock {
            let previous = try layout.readMarker()
            let (identifier, candidate) = try layout.makeGeneration()
            var published = false
            defer {
                if !published { try? FileManager.default.removeItem(at: candidate) }
            }
            let manifest = try RecoveryPackage.decrypt(source, into: candidate, password: password)
            let database = candidate.appendingPathComponent(StoreSchema.databaseName)
            let version = try layout.validate(database, as: State.self)
            guard version == manifest.schemaVersion else { throw StoreError.invalidBackup }
            if version < StoreSchema.current {
                try layout.migrate(database: database, version: version, as: State.self)
            }
            let connection = try SQLiteConnection(url: database, access: .readOnly)
            let state = try connection.loadState(State.self, version: StoreSchema.current)
            try beforeActivation(state)
            // Before replacing the live generation, retain a verified complete recovery package.
            _ = try layout.keepRecovery(of: layout.database(previous.current), as: State.self)
            try layout.publish(GenerationMarker(current: identifier, previous: previous.current)) {
                published = true
            }
            return state
        }
    }
}

private struct GenerationMarker: Codable {
    let current: String
    let previous: String?
}

private struct StoreLayout: Sendable {
    let root: URL

    var marker: URL { root.appendingPathComponent("active-generation.json") }
    private var generations: URL { root.appendingPathComponent("Generations", isDirectory: true) }
    private var recovery: URL { root.appendingPathComponent("Recovery", isDirectory: true) }
    private var staging: URL { root.appendingPathComponent("Staging", isDirectory: true) }
    var hasMarker: Bool { pathPresent(marker) }
    var hasPriorData: Bool {
        [generations, recovery, staging].contains(where: pathPresent)
    }

    private func pathPresent(_ url: URL) -> Bool {
        var status = stat()
        // A dangling link or inaccessible entry is not evidence of a first launch.
        return lstat(url.path, &status) == 0 || errno != ENOENT
    }

    static func ensurePrivateDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        let resources = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard resources.isDirectory == true, resources.isSymbolicLink != true else {
            throw StoreError.invalidActiveGeneration
        }
    }

    func withLock<T>(_ operation: () throws -> T) throws -> T {
        let path = root.appendingPathComponent("writer.lock").path
        let descriptor = Darwin.open(path, O_CREAT | O_RDWR | O_NOFOLLOW, mode_t(0o600))
        guard descriptor >= 0 else { throw StoreError.database("could not open maintenance lock") }
        defer { Darwin.close(descriptor) }
        // Kernel-managed advisory lock is released on process exit, including a forced quit.
        var result: Int32
        repeat { result = flock(descriptor, LOCK_EX) } while result == -1 && errno == EINTR
        guard result == 0 else { throw StoreError.database("could not lock learning data") }
        defer { flock(descriptor, LOCK_UN) }
        return try operation()
    }

    func initialize<State: Codable>(_ initial: State) throws {
        let (identifier, directory) = try makeGeneration()
        let file = directory.appendingPathComponent(StoreSchema.databaseName)
        let connection = try SQLiteConnection(url: file, access: .create)
        try connection.transaction {
            try connection.execute("PRAGMA application_id = \(StoreSchema.applicationID)")
            try connection.createCurrentTable()
            try connection.write(
                payload: JSONEncoder().encode(initial) as Data,
                statement: "INSERT INTO app_state VALUES (1, ?)"
            )
            try connection.execute("PRAGMA user_version = \(StoreSchema.current)")
        }
        _ = try validate(file, as: State.self)
        try publish(GenerationMarker(current: identifier, previous: nil))
    }

    func makeGeneration() throws -> (String, URL) {
        try Self.ensurePrivateDirectory(generations)
        let id = UUID().uuidString
        let directory = generations.appendingPathComponent(id, isDirectory: true)
        try Self.ensurePrivateDirectory(directory)
        return (id, directory)
    }

    func makeTemporaryDirectory() throws -> URL {
        try Self.ensurePrivateDirectory(staging)
        let directory = staging.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try Self.ensurePrivateDirectory(directory)
        return directory
    }

    /// Called only after an active generation has been verified and under the maintenance lock.
    /// Staging contains temporary export copies and cannot contain an active database generation.
    func cleanInterruptedExports() {
        guard let values = try? staging.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory == true, values.isSymbolicLink != true,
              let entries = try? FileManager.default.contentsOfDirectory(
                at: staging, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]
              ) else { return }
        for entry in entries where UUID(uuidString: entry.lastPathComponent) != nil {
            guard let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true else { continue }
            try? FileManager.default.removeItem(at: entry)
        }
    }

    func database(_ generation: String) throws -> URL {
        guard UUID(uuidString: generation)?.uuidString == generation else {
            throw StoreError.invalidActiveGeneration
        }
        let directory = generations.appendingPathComponent(generation, isDirectory: true)
        for folder in [generations, directory] {
            let values = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw StoreError.invalidActiveGeneration
            }
        }
        let file = directory.appendingPathComponent(StoreSchema.databaseName)
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw StoreError.invalidDatabase
        }
        return file
    }

    func readMarker() throws -> GenerationMarker {
        do {
            let values = try marker.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, size <= 256 else { throw StoreError.invalidActiveGeneration }
            let value = try JSONDecoder().decode(GenerationMarker.self, from: Data(contentsOf: marker))
            guard UUID(uuidString: value.current)?.uuidString == value.current else {
                throw StoreError.invalidActiveGeneration
            }
            if let previous = value.previous {
                guard UUID(uuidString: previous)?.uuidString == previous, previous != value.current else {
                    throw StoreError.invalidActiveGeneration
                }
            }
            return value
        } catch {
            throw StoreError.invalidActiveGeneration
        }
    }

    func openActive(access: SQLiteConnection.Access) throws -> SQLiteConnection {
        let pointer = try readMarker()
        return try SQLiteConnection(url: database(pointer.current), access: access)
    }

    func publish(_ generation: GenerationMarker, onPublished: () -> Void = {}) throws {
        let data = try JSONEncoder().encode(generation)
        let temporary = root.appendingPathComponent(".active-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try data.write(to: temporary, options: .withoutOverwriting)
        let handle = try FileHandle(forWritingTo: temporary)
        defer { try? handle.close() }
        try handle.synchronize()
        try syncDirectory(generations.appendingPathComponent(generation.current))
        try syncDirectory(generations)
        // The generation is complete before this same-volume atomic rename becomes visible.
        guard Darwin.rename(temporary.path, marker.path) == 0 else {
            throw StoreError.database("could not activate verified generation")
        }
        // The marker is already live. Never clean this generation as staging if flush fails.
        onPublished()
        try syncDirectory(root)
    }

    private func syncDirectory(_ url: URL) throws {
        let directory = Darwin.open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard directory >= 0 else { throw StoreError.database("could not open generation directory") }
        defer { Darwin.close(directory) }
        guard Darwin.fsync(directory) == 0 else { throw StoreError.database("could not synchronize generation") }
    }

    func validate<State: Decodable>(_ database: URL, as type: State.Type) throws -> Int {
        let connection = try SQLiteConnection(url: database, access: .readOnly)
        let version = try connection.schemaVersion()
        try connection.checkIntegrity()
        _ = try connection.loadState(type, version: version)
        return version
    }

    func createVerifiedPackage<State: Decodable>(
        from origin: URL, to directory: URL, as type: State.Type
    ) throws -> BackupManifest {
        let snapshot = directory.appendingPathComponent(StoreSchema.databaseName)
        let source = try SQLiteConnection(url: origin, access: .readOnly)
        let target = try SQLiteConnection(url: snapshot, access: .create)
        try source.snapshot(to: target)
        let version = try validate(snapshot, as: type)
        let manifest = try BackupManifest(database: snapshot, schemaVersion: version)
        try RecoveryPackage.writeManifest(manifest, directory: directory)
        return try RecoveryPackage.verifyPackage(at: directory)
    }

    func keepRecovery<State: Decodable>(of database: URL, as type: State.Type) throws -> URL {
        try Self.ensurePrivateDirectory(recovery)
        let package = recovery.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try Self.ensurePrivateDirectory(package)
        do {
            _ = try createVerifiedPackage(from: database, to: package, as: type)
            try syncDirectory(package)
            try syncDirectory(recovery)
            return package
        } catch {
            try? FileManager.default.removeItem(at: package)
            throw error
        }
    }

    func upgrade<State: Decodable>(
        from previous: GenerationMarker, database: URL, version: Int, as type: State.Type
    ) throws {
        let verifiedPackage = try keepRecovery(of: database, as: type)
        let (identifier, directory) = try makeGeneration()
        let candidate = directory.appendingPathComponent(StoreSchema.databaseName)
        var published = false
        defer {
            if !published { try? FileManager.default.removeItem(at: directory) }
        }
        try FileManager.default.copyItem(
            at: verifiedPackage.appendingPathComponent(StoreSchema.databaseName), to: candidate
        )
        try migrate(database: candidate, version: version, as: type)
        try publish(GenerationMarker(current: identifier, previous: previous.current)) {
            published = true
        }
    }

    func migrate<State: Decodable>(database: URL, version: Int, as type: State.Type) throws {
        // Version zero is a deliberately synthetic, non-destructive migration used for regression tests.
        // Future destructive migrations require explicit authorization and a verified recovery package.
        guard version == 0 else { throw StoreError.unsupportedSchema(version) }
        let connection = try SQLiteConnection(url: database, access: .existing)
        try connection.transaction {
            try connection.createCurrentTable()
            try connection.execute("INSERT INTO app_state SELECT 1, snapshot FROM learning_snapshot")
            try connection.execute("PRAGMA user_version = 1")
        }
        _ = try validate(database, as: type)
    }
}
