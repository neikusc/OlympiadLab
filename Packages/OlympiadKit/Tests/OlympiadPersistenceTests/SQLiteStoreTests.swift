import Foundation
import Testing
@testable import OlympiadPersistence

private struct Fixture: Codable, Equatable, Sendable {
    var attemptCount = 0
    var approvedRevision = "math/01@1"
    var asset = Data([137, 80, 78, 71])
}

private struct FixtureFailure: Error {}

private func withFixtureDirectory(
    _ body: (URL) async throws -> Void
) async throws {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("olympiad-persistence-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try await body(folder)
}

@Test func durableTransactionsAndConcurrentWriters() async throws {
    try await withFixtureDirectory { folder in
        let store = try SQLiteStore(root: folder, initial: Fixture())
        let writer = try SQLiteStore(root: folder, initial: Fixture(attemptCount: 900))
        await #expect(throws: FixtureFailure.self) {
            try await store.update { state in
                state.attemptCount += 99
                throw FixtureFailure()
            } as Void
        }
        let initial = try await store.read()
        #expect(initial == Fixture())

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<28 {
                group.addTask {
                    try await (index.isMultiple(of: 2) ? store : writer).update {
                        $0.attemptCount += 1
                    }
                }
            }
            try await group.waitForAll()
        }
        let reopened = try SQLiteStore(root: folder, initial: Fixture())
        let restored = try await reopened.read()
        #expect(restored == Fixture(attemptCount: 28))
    }
}

@Test func encryptedRestoreDeniesWrongPasswordAndRequiresApproval() async throws {
    try await withFixtureDirectory { folder in
        let root = folder.appendingPathComponent("live", isDirectory: true)
        let store = try SQLiteStore(root: root, initial: Fixture(attemptCount: 12))
        let secondProcess = try SQLiteStore(root: root, initial: Fixture())
        let backup = folder.appendingPathComponent("student.olympiadbackup")
        let correctPassword = "synthetic fixture password"
        try await store.exportBackup(to: backup, password: correctPassword)
        try await store.update { $0.attemptCount = 31 }
        let stateBefore = try await store.read()
        #expect(stateBefore.attemptCount == 31)
        await #expect(throws: StoreError.invalidBackup) {
            try await store.restoreBackup(from: backup, password: "wrong password") { _ in }
        }
        await #expect(throws: FixtureFailure.self) {
            try await store.restoreBackup(from: backup, password: correctPassword) { _ in
                throw FixtureFailure()
            }
        }
        let afterRejections = try await store.read()
        #expect(afterRejections == stateBefore)
        let result = try await store.restoreBackup(from: backup, password: correctPassword) {
            guard $0.attemptCount == 12 else { throw FixtureFailure() }
        }
        #expect(result == Fixture(attemptCount: 12))
        let reopened = try SQLiteStore(root: root, initial: Fixture())
        let afterReopen = try await reopened.read()
        #expect(afterReopen == result)
        #expect(try await secondProcess.read() == result)
        let recoveries = try FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("Recovery"), includingPropertiesForKeys: nil
        )
        #expect(recoveries.count == 1)
        let retained = try #require(recoveries.first).appendingPathComponent("learning.sqlite3")
        let previous = try SQLiteConnection(url: retained, access: .readOnly)
        #expect(try previous.loadState(Fixture.self, version: 1) == stateBefore)
    }
}

@Test func reorderedOrMissingAuthenticatedChunksCannotActivate() async throws {
    try await withFixtureDirectory { folder in
        let store = try SQLiteStore(
            root: folder.appendingPathComponent("live"),
            initial: Fixture(attemptCount: 8, asset: Data(repeating: 0x54, count: 2_000_000))
        )
        let backup = folder.appendingPathComponent("large.olympiadbackup")
        let password = "synthetic fixture password"
        try await store.exportBackup(to: backup, password: password)
        try await store.update { $0.attemptCount = 29 }
        let bytes = try Data(contentsOf: backup)
        let headerSize = 24
        var start = headerSize
        var frames: [Data] = []
        while start < bytes.count {
            let length = bytes[start..<(start + 4)].reduce(0) { ($0 << 8) | Int($1) }
            let end = start + 4 + length
            frames.append(Data(bytes[start..<end]))
            start = end
        }
        try #require(frames.count >= 4)
        for reason in ["reordered", "missing"] {
            var altered = frames
            if reason == "reordered" {
                altered.swapAt(1, 2)
            } else {
                altered.remove(at: 1)
            }
            var file = Data(bytes.prefix(headerSize))
            for frame in altered { file.append(frame) }
            let modified = folder.appendingPathComponent(reason)
            try file.write(to: modified)
            await #expect(throws: StoreError.invalidBackup) {
                try await store.restoreBackup(from: modified, password: password) { _ in }
            }
            #expect(try await store.read().attemptCount == 29)
        }
    }
}

@Test func changedOrIncompleteEncryptedBackupCannotReplaceCurrentState() async throws {
    try await withFixtureDirectory { folder in
        let root = folder.appendingPathComponent("live", isDirectory: true)
        let store = try SQLiteStore(root: root, initial: Fixture(attemptCount: 7))
        let backup = folder.appendingPathComponent("fixture.olympiadbackup")
        let password = "synthetic password"
        try await store.exportBackup(to: backup, password: password)
        try await store.update { $0.attemptCount = 50 }
        let bytes = try Data(contentsOf: backup)
        var changed = bytes
        changed[changed.count - 5] ^= 0x80
        let modified = folder.appendingPathComponent("changed.olympiadbackup")
        try changed.write(to: modified)
        await #expect(throws: StoreError.invalidBackup) {
            try await store.restoreBackup(from: modified, password: password) { _ in }
        }
        let truncated = folder.appendingPathComponent("truncated.olympiadbackup")
        try bytes.dropLast(9).write(to: truncated)
        await #expect(throws: StoreError.invalidBackup) {
            try await store.restoreBackup(from: truncated, password: password) { _ in }
        }
        let unchanged = try await store.read()
        #expect(unchanged.attemptCount == 50)
    }
}

@Test func missingOrFutureStoreDoesNotResetLearningData() async throws {
    try await withFixtureDirectory { folder in
        let store = try SQLiteStore(root: folder, initial: Fixture(attemptCount: 43))
        #expect(try await store.read().attemptCount == 43)
        let active = folder.appendingPathComponent("active-generation.json")
        let entry = try JSONSerialization.jsonObject(with: Data(contentsOf: active)) as? [String: Any]
        let generation = try #require(entry?["current"] as? String)
        let database = folder.appendingPathComponent("Generations/\(generation)/learning.sqlite3")
        let connection = try SQLiteConnection(url: database, access: .existing)
        try connection.execute("PRAGMA user_version = 99")
        #expect(throws: StoreError.unsupportedSchema(99)) {
            try SQLiteStore(root: folder, initial: Fixture())
        }
        try connection.execute("PRAGMA user_version = 1")
        try FileManager.default.removeItem(at: active)
        #expect(throws: StoreError.invalidActiveGeneration) {
            try SQLiteStore(root: folder, initial: Fixture())
        }
        #expect(FileManager.default.fileExists(atPath: database.path))
        #expect(try connection.loadState(Fixture.self, version: 1).attemptCount == 43)
    }
}

@Test func syntheticMigrationVerifiesRecoveryAndRetainsPreviousGeneration() async throws {
    try await withFixtureDirectory { root in
        let fixture = Fixture(attemptCount: 11)
        let legacyGeneration = UUID().uuidString
        let legacyDir = root.appendingPathComponent("Generations/\(legacyGeneration)", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        let legacyDatabase = legacyDir.appendingPathComponent("learning.sqlite3")
        let connection = try SQLiteConnection(url: legacyDatabase, access: .create)
        try connection.execute("PRAGMA application_id = \(StoreSchema.applicationID)")
        try connection.execute("CREATE TABLE learning_snapshot (snapshot BLOB NOT NULL)")
        try connection.write(payload: JSONEncoder().encode(fixture), statement: "INSERT INTO learning_snapshot VALUES (?)")
        try Data("{\"current\":\"\(legacyGeneration)\"}".utf8)
            .write(to: root.appendingPathComponent("active-generation.json"))
        let migrated = try SQLiteStore(root: root, initial: Fixture())
        #expect(try await migrated.read() == fixture)
        #expect(try connection.scalarInt("PRAGMA user_version") == 0)
        #expect(try connection.loadState(Fixture.self, version: 0) == fixture)
        let recoveries = try FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("Recovery"), includingPropertiesForKeys: nil
        )
        #expect(recoveries.count == 1)
    }
}

@Test func failedCandidateMigrationLeavesAuthoritativeGenerationAndVerifiedRecovery() async throws {
    try await withFixtureDirectory { root in
        let original = Fixture(attemptCount: 17)
        let id = UUID().uuidString
        let active = root.appendingPathComponent("Generations/\(id)", isDirectory: true)
        try FileManager.default.createDirectory(at: active, withIntermediateDirectories: true)
        let database = active.appendingPathComponent("learning.sqlite3")
        let legacy = try SQLiteConnection(url: database, access: .create)
        try legacy.execute("PRAGMA application_id = \(StoreSchema.applicationID)")
        try legacy.execute("CREATE TABLE learning_snapshot (snapshot BLOB NOT NULL)")
        try legacy.write(payload: JSONEncoder().encode(original), statement: "INSERT INTO learning_snapshot VALUES (?)")
        // The additive migration collides with a table only in the synthetic fixture.
        try legacy.createCurrentTable()
        let marker = root.appendingPathComponent("active-generation.json")
        let originalMarker = Data("{\"current\":\"\(id)\"}".utf8)
        try originalMarker.write(to: marker)

        #expect(throws: StoreError.self) {
            try SQLiteStore(root: root, initial: Fixture())
        }
        #expect(try Data(contentsOf: marker) == originalMarker)
        #expect(try legacy.loadState(Fixture.self, version: 0) == original)
        let recoveries = try FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("Recovery"), includingPropertiesForKeys: nil
        )
        let backup = try #require(recoveries.first)
        #expect(try RecoveryPackage.verifyPackage(at: backup).schemaVersion == 0)
        let snapshot = try SQLiteConnection(
            url: backup.appendingPathComponent("learning.sqlite3"), access: .readOnly
        )
        #expect(try snapshot.loadState(Fixture.self, version: 0) == original)
    }
}

@Test func migrationRehearsalUsesAndRemovesOnlyItsOwnScratchStore() async throws {
    try await withFixtureDirectory { workspace in
        let unrelated = workspace.appendingPathComponent("existing", isDirectory: true)
        let existing = try SQLiteStore(root: unrelated, initial: Fixture(attemptCount: 41))
        let originalFiles = try Set(FileManager.default.contentsOfDirectory(atPath: workspace.path))
        let sample = Fixture(attemptCount: 7, approvedRevision: "synthetic@1", asset: Data([1, 2, 3]))

        let migrated = try await SQLiteStore<Fixture>.rehearseMigration(in: workspace, sample: sample)

        #expect(migrated == sample)
        #expect(try await existing.read() == Fixture(attemptCount: 41))
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: workspace.path)) == originalFiles)
    }
}
