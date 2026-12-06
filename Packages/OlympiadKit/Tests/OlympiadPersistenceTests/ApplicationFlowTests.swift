import Foundation
import OlympiadContent
import OlympiadCore
@testable import OlympiadPersistence
import Testing

private struct IntegrationStore: Codable, Sendable {
    var learning = LearningState(timeZoneID: "UTC")
    var catalog = CatalogLibrary()
    var assets: [String: Data] = [:]
    var protectedSetup = true
    var mutationSequence: UInt64? = 0
}

private enum SimulatedInterruption: Error { case beforeCommit }

private let repository = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

@Test func readsCapturedVersionOneDatabaseAndHistoricalAssets() throws {
    let source = repository.appending(path: "Tests/Fixtures/Compatibility/olympiadlab-1.0-synthetic.sqlite3")
    let db = try SQLiteConnection(url: source, access: .readOnly)
    #expect(try db.schemaVersion() == 1)
    let state = try db.loadState(IntegrationStore.self, version: 1)
    try state.learning.validate()
    try state.catalog.validate()
    #expect(state.learning.profiles.count == 2)
    #expect(state.learning.attempts.contains { $0.phase == .paused })
    #expect(state.learning.attempts.contains { $0.result?.correctCount == 1 })
    #expect(state.learning.reviews.first?.rating == 3)
    let refs = state.catalog.approvedProblems.flatMap { $0.figures + ($0.blocks ?? []).compactMap(\.figure) }
    #expect(!refs.isEmpty)
    for ref in refs { #expect(state.assets[ref.sha256]?.count == ref.byteCount) }
}

@Test func approvedTestSurvivesRecoveryAndEncryptedRestore() async throws {
    let fixtureDirectory = ProcessInfo.processInfo.environment["OLYMPIAD_CAPTURE_SYNTHETIC_FIXTURE"].map(URL.init(fileURLWithPath:))
    let directory = fixtureDirectory ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { if fixtureDirectory == nil { try? FileManager.default.removeItem(at: directory) } }
    let root = directory.appending(path: "active")
    let store = try SQLiteStore(root: root, initial: IntegrationStore())
    let sample = repository.appending(path: "Tests/Fixtures/Content/SampleContent/grade-5")
    let validated = try ContentImporter.validate(folder: sample)
    let originalAssets = try validated.assetData()
    let child = StudentProfile(name: "Synthetic student", grade: 5)
    let otherChild = StudentProfile(name: child.name, grade: 5)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    try await store.update { state in
        try state.learning.saveProfile(child, role: .parent)
        try state.learning.saveProfile(otherChild, role: .parent)
        try state.learning.saveSettings(TestSettings(durationMinutes: 45), profileID: child.id, role: .parent)
        try state.catalog.stage(validated)
        state.assets = originalAssets
    }
    let pending = try await store.read()
    #expect(pending.catalog.approvedTests.isEmpty)
    let request = UUID()
    await #expect(throws: LearningError.self) {
        try await store.update { state in
            try state.learning.start(profileID: child.id, requestID: request, tests: state.catalog.approvedTests,
                                     problems: state.catalog.approvedProblems, now: now)
        }
    }
    try await store.update { state in
        let reviewer = ContentReviewer(id: "synthetic-reviewer", role: .parent)
        let rows = state.catalog.pendingReviews.sorted { $0.kind == .problem && $1.kind == .test }
        for row in rows {
            try state.catalog.review(row.revision, kind: row.kind, decision: .approve, reviewer: reviewer, at: now)
        }
    }
    let concurrent = try SQLiteStore(root: root, initial: IntegrationStore())
    let start: @Sendable (inout IntegrationStore) throws -> UUID = { state in
        try state.learning.start(profileID: child.id, requestID: request, tests: state.catalog.approvedTests,
                                 problems: state.catalog.approvedProblems, now: now, topics: state.catalog.topics)
    }
    async let firstID = store.update(start)
    async let retriedID = concurrent.update(start)
    let (id, reusedID) = try await (firstID, retriedID)
    #expect(id == reusedID)
    #expect(try await store.read().learning.attempts.count == 1)
    let firstAnswer = try #require(validated.manifest.problems.first?.rule.correctChoiceID
                                   ?? validated.manifest.problems.first?.rule.accepted.first)
    await #expect(throws: SimulatedInterruption.self) {
        try await store.update { state in
            try state.learning.withAttempt(id, profileID: child.id) { attempt in
                _ = try attempt.submit(firstAnswer, at: 0, now: now.addingTimeInterval(1))
            }
            throw SimulatedInterruption.beforeCommit
        }
    }
    #expect(try await concurrent.read().learning.attempts[0].questions[0].submissions.isEmpty)
    await #expect(throws: LearningError.self) {
        try await concurrent.update { state in
            try state.learning.withAttempt(id, profileID: otherChild.id) { try $0.navigate(to: 1) }
        }
    }
    try await store.update { state in
        try state.learning.saveSettings(TestSettings(durationMinutes: 30), profileID: child.id, role: .parent)
        try state.learning.withAttempt(id, profileID: child.id) { attempt in
            _ = try attempt.submit(firstAnswer, at: 0, now: now.addingTimeInterval(1))
            try attempt.navigate(to: 1)
            try attempt.pause(now: now.addingTimeInterval(2))
        }
    }
    let reopen = try SQLiteStore(root: root, initial: IntegrationStore())
    try await reopen.update { $0.learning.recover(now: now.addingTimeInterval(86_400), interrupted: true) }
    let recoveredState = try await reopen.read()
    let paused = try #require(recoveredState.learning.attempts.first)
    #expect(recoveredState.learning.settings(for: child.id).durationMinutes == 30)
    #expect(paused.settings.durationMinutes == 45)
    #expect(paused.phase == .paused)
    #expect(paused.cursor == 1)
    #expect(paused.questions[0].isCorrect)
    #expect(paused.remaining(at: now.addingTimeInterval(86_400)) == 2698)
    try await reopen.update { state in
        try state.learning.withAttempt(id, profileID: child.id) {
            try $0.resume(now: now.addingTimeInterval(86_400))
            try $0.finish(now: now.addingTimeInterval(86_405))
        }
    }
    let finished = try await reopen.read()
    let original = try #require(finished.learning.attempts.first?.result)
    #expect(original.correctCount == 1)
    try await reopen.update { state in
        try state.learning.withAttempt(id, profileID: child.id) { try $0.finish(now: now.addingTimeInterval(86_406)) }
    }
    #expect(try await reopen.read().learning.attempts.first?.result == original)
    try await reopen.update { state in
        _ = try state.learning.practice(firstAnswer, profileID: child.id, attemptID: id, index: 0,
                                        now: now.addingTimeInterval(86_410))
        try state.learning.saveReflection(profileID: child.id, attemptID: id, index: 0, rating: 3,
                                          mistakes: [], notes: "", now: now.addingTimeInterval(86_411))
        let interrupted = try state.learning.start(profileID: otherChild.id, requestID: UUID(),
                                                   tests: state.catalog.approvedTests, problems: state.catalog.approvedProblems,
                                                   now: now.addingTimeInterval(86_420))
        try state.learning.withAttempt(interrupted, profileID: otherChild.id) {
            try $0.pause(now: now.addingTimeInterval(86_425))
        }
    }
    let package = directory.appending(path: "fixture.olympiadbackup")
    try await reopen.exportBackup(to: package, password: "synthetic-backup-passphrase")
    let destination = try SQLiteStore(root: directory.appending(path: "restored"), initial: IntegrationStore())
    let restored = try await destination.restoreBackup(from: package, password: "synthetic-backup-passphrase") {
        try $0.learning.validate()
    }
    #expect(restored.assets == originalAssets)
    #expect(restored.catalog.approvedTests.count == 1)
    #expect(restored.learning.attempts.first?.result == original)
    #expect(restored.learning.reviews.first?.submissions.first?.correct == true)
    #expect(restored.learning.reviews.first?.rating == 3)
    #expect(restored.learning.attempts.first(where: { $0.profileID == otherChild.id })?.phase == .paused)
}
