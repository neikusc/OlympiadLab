import AppKit
import CryptoKit
import Foundation
import Observation
import OlympiadContent
import OlympiadCore
import OlympiadPersistence
import UniformTypeIdentifiers

struct ApplicationState: Codable, Sendable {
    var learning = LearningState()
    var catalog = CatalogLibrary()
    var assets: [String: Data] = [:]
    var protectedSetup = false
    var mutationSequence: UInt64?
    var archivedContestSubjects: [String: String]?
    var archivedContestAttempts: [ContestAttempt]?
}

@MainActor @Observable
final class AppModel {
    private var store: SQLiteStore<ApplicationState>?
    private var state = ApplicationState()
    private var opening = false
    private(set) var ready = false
    private(set) var busy = false
    private(set) var role: LearningRole?
    private(set) var configuredParent = false
    private(set) var recoveryRequired = false
    private(set) var configuredDeveloper = false
    private(set) var developerPreview: CatalogManifest?
    private(set) var developerReport = ""
    private var previewAssets: [String: Data] = [:]
    var error: String?
    var notice: String?
    var recoveryCode: String?

    private let credentials: LocalCredentials
    private let clock: @Sendable () -> Date
    let contestDirectory: URL?
    let archivedContests: [ArchivedContest]

    init(clock: @escaping @Sendable () -> Date = { .now }) {
        self.clock = clock
        let directory = Bundle.main.resourceURL?.appendingPathComponent("ContestArchive", isDirectory: true)
        contestDirectory = directory
        archivedContests = directory.map(ArchivedContest.load(in:)) ?? []
        let session = Self.testSession
        credentials = LocalCredentials(
            service: (Bundle.main.bundleIdentifier ?? "org.olympiadlab.mac") + ".credentials",
            ephemeral: session != nil
        )
    }

    private static var testSession: UUID? {
        #if DEBUG
        ProcessInfo.processInfo.environment["OLYMPIAD_UI_TEST_SESSION"].flatMap(UUID.init(uuidString:))
        #else
        nil
        #endif
    }

    var profiles: [StudentProfile] { role == .developer ? [] : state.learning.profiles }

    func subject(for contest: ArchivedContest) -> String {
        state.archivedContestSubjects?[contest.id] ?? contest.subject
    }

    func contestAttempts(for student: UUID) -> [ContestAttempt] {
        guard role?.permits(profileID: student) == true else { return [] }
        return (state.archivedContestAttempts ?? []).filter { $0.profileID == student }.sorted { $0.startedAt > $1.startedAt }
    }

    func startContest(_ contest: ArchivedContest) async throws -> UUID {
        guard let student = studentID, let sheet = contest.sheet else { throw AppAccessError.denied }
        return try await update { [clock] state in
            var attempts = state.archivedContestAttempts ?? []
            if let active = attempts.first(where: {
                $0.profileID == student && $0.contestID == contest.id && $0.documentDigest == sheet.digest && $0.submittedAt == nil
            }) { return active.id }
            let attempt = try ContestAttempt(profileID: student, contestID: contest.id, title: contest.displayTitle,
                                             documentDigest: sheet.digest, questionCount: sheet.questionCount,
                                             choices: sheet.choices, numericRules: sheet.numericRules, startedAt: clock())
            attempts.append(attempt)
            state.archivedContestAttempts = attempts
            return attempt.id
        }
    }

    private func updateContest(_ id: UUID, _ change: @Sendable (inout ContestAttempt) throws -> Void) async throws {
        guard let student = studentID else { throw AppAccessError.denied }
        try await update { state in
            guard var attempts = state.archivedContestAttempts,
                  let index = attempts.firstIndex(where: { $0.id == id && $0.profileID == student }) else { throw AppAccessError.denied }
            try change(&attempts[index])
            state.archivedContestAttempts = attempts
        }
    }

    func selectContestAnswer(_ answer: String?, question: Int, attempt: UUID) async throws {
        try await updateContest(attempt) { try $0.select(answer, at: question) }
    }

    func submitContestNumericAnswer(_ answer: String, question: Int, attempt: UUID) async throws {
        try await updateContest(attempt) { try $0.submitNumeric(answer, at: question) }
    }

    func submitContest(_ id: UUID, contest: ArchivedContest) async throws {
        guard let sheet = contest.sheet else { throw AppAccessError.unavailable }
        try await updateContest(id) { [clock] attempt in
            guard attempt.contestID == contest.id, attempt.documentDigest == sheet.digest else { throw AppAccessError.denied }
            try attempt.submit(key: sheet.answerKey, at: clock())
        }
    }

    func setSubject(_ value: String, for contest: ArchivedContest) async throws {
        guard role == .parent, archivedContests.contains(where: { $0.id == contest.id }) else { throw AppAccessError.denied }
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...60).contains(value.count), !value.contains(where: \.isNewline) else { throw LearningError.invalidSettings }
        let subject = (archivedContests.map(subject(for:)).first { $0.caseInsensitiveCompare(value) == .orderedSame }) ?? value
        let id = contest.id
        try await update { $0.archivedContestSubjects = ($0.archivedContestSubjects ?? [:]).merging([id: subject]) { _, new in new } }
    }
    var studentID: UUID? { if case let .student(id) = role { return id }; return nil }
    var catalog: CatalogLibrary { role == .parent || role == .developer ? state.catalog : CatalogLibrary() }
    var topics: [Topic] { state.catalog.topics.isEmpty ? Topic.mathematics : state.catalog.topics }
    var timeZone: TimeZone { TimeZone(identifier: state.learning.timeZoneID) ?? .gmt }
    var sampleFolders: [URL] {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("SampleContent"),
              let all = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        return all.filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent("manifest.json").path) }
            .sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
    }

    func open() async {
        guard !opening, store == nil else { return }
        opening = true
        defer { opening = false }
        do {
            let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
            let root = Self.testSession.map {
                FileManager.default.temporaryDirectory.appendingPathComponent("olympiad-ui-" + $0.uuidString)
            } ?? base.appendingPathComponent("OlympiadLab", isDirectory: true)
            let store = try await Task.detached { try SQLiteStore(root: root, initial: ApplicationState()) }.value
            try await store.update { [clock] in $0.learning.recover(now: clock(), interrupted: true) }
            state = try await store.read()
            configuredParent = try credentials.exists(LocalCredentials.parent)
            configuredDeveloper = try credentials.exists(LocalCredentials.developer)
            recoveryRequired = state.protectedSetup && !configuredParent
            self.store = store
            ready = true
        } catch { show(error) }
    }

    func perform(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await work() } catch { show(error) }
    }

    private func show(_ error: Error) {
        if (error as? CocoaError)?.code != .userCancelled { self.error = error.localizedDescription }
    }

    private func requireStore() throws -> SQLiteStore<ApplicationState> {
        guard let store else { throw AppAccessError.unavailable }
        return store
    }

    private func update<T: Sendable>(_ body: @Sendable (inout ApplicationState) throws -> T) async throws -> T {
        let store: any LearningTransactions<ApplicationState> = try requireStore()
        let (result, committed) = try await store.update { state in
            let result = try body(&state)
            state.mutationSequence = (state.mutationSequence ?? 0) + 1
            return (result, state)
        }
        if (committed.mutationSequence ?? 0) >= (state.mutationSequence ?? 0) {
            state = committed
        }
        return result
    }

    func setupParent(_ password: String) async throws {
        guard role == nil, !configuredParent, !recoveryRequired, !state.protectedSetup else {
            throw AppAccessError.denied
        }
        try credentials.set(password, for: LocalCredentials.parent, createOnly: true)
        let code = try credentials.issueRecoveryCode()
        try await update { $0.protectedSetup = true }
        configuredParent = true
        role = .parent
        recoveryCode = code
    }

    func recoveryRetryDate() -> Date? {
        // Verification still enforces the limit and reports Keychain errors.
        try? credentials.recoveryRetryDate()
    }

    func recoverParent(code: String, password: String) async throws {
        guard role == nil, configuredParent || recoveryRequired else { throw AppAccessError.denied }
        let replacementCode = try await credentials.recoverParent(code: code, newPassword: password)
        try await update { $0.protectedSetup = true }
        configuredParent = true
        recoveryRequired = false
        role = .parent
        recoveryCode = replacementCode
    }

    func login(_ role: LearningRole, password: String) async throws {
        guard self.role == nil else { throw AppAccessError.denied }
        switch role {
        case .parent: try credentials.verify(password, for: LocalCredentials.parent)
        case .developer: try credentials.verify(password, for: LocalCredentials.developer)
        case let .student(id):
            guard state.learning.profiles.contains(where: { $0.id == id }) else { throw AppAccessError.denied }
            let passwordless = try credentials.allowsPasswordlessAccess(for: id)
            if !password.isEmpty || !passwordless {
                try credentials.verify(password, for: id.uuidString)
            }
        }
        self.role = role
    }

    func allowsPasswordlessAccess(for student: UUID) throws -> Bool {
        guard role == nil, state.learning.profiles.contains(where: { $0.id == student }) else {
            throw AppAccessError.denied
        }
        return try credentials.allowsPasswordlessAccess(for: student)
    }

    func lock() async {
        guard !busy else { return }
        role = nil
        developerPreview = nil
        previewAssets = [:]
        developerReport = ""
        recoveryCode = nil
        notice = nil
    }

    func createProfile(name: String, password: String) async throws -> UUID {
        guard role == nil || role == .parent else { throw AppAccessError.denied }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = StudentProfile(name: name)
        try profile.validate()
        if password.isEmpty {
            try credentials.allowPasswordlessAccess(for: profile.id, createOnly: true)
        } else {
            try credentials.set(password, for: profile.id.uuidString, createOnly: true)
        }
        let editingRole = role ?? .student(profile.id)
        try await update { try $0.learning.saveProfile(profile, role: editingRole) }
        if role == nil { role = .student(profile.id) }
        return profile.id
    }

    func updateProfile(_ profile: StudentProfile, settings: TestSettings) async throws {
        guard role == .parent else { throw AppAccessError.denied }
        try await update {
            try $0.learning.saveProfile(profile, role: .parent)
            try $0.learning.saveSettings(settings, profileID: profile.id, role: .parent)
        }
        notice = "Settings saved."
    }

    func resetStudentCredential(_ id: UUID, password: String) throws {
        guard role == .parent, state.learning.profiles.contains(where: { $0.id == id }) else {
            throw AppAccessError.denied
        }
        if password.isEmpty {
            try credentials.allowPasswordlessAccess(for: id)
            notice = "This student can now open their profile without a passphrase."
        } else {
            try credentials.set(password, for: id.uuidString)
            notice = "Student passphrase updated."
        }
    }

    func setDeveloperCredential(_ password: String) throws {
        guard role == .parent else { throw AppAccessError.denied }
        try credentials.set(password, for: LocalCredentials.developer)
        configuredDeveloper = true
        notice = "Separate developer access is enabled."
    }

    func settings(_ id: UUID) -> TestSettings? {
        guard role?.permits(profileID: id) == true else { return nil }
        return state.learning.settings(for: id)
    }

    func attempts(_ id: UUID) -> [OfficialAttempt] {
        guard role?.permits(profileID: id) == true else { return [] }
        return state.learning.attempts.filter { $0.profileID == id }.sorted { $0.startedAt > $1.startedAt }
    }

    func attempt(_ id: UUID, owner: UUID) -> OfficialAttempt? {
        attempts(owner).first { $0.id == id }
    }

    func start() async throws -> UUID {
        guard let id = studentID else { throw AppAccessError.denied }
        let request = UUID()
        return try await update { [clock] in
            try $0.learning.start(profileID: id, requestID: request, catalog: $0.catalog, now: clock())
        }
    }

    func checkClock() async {
        guard !busy, ready,
              state.learning.attempts.contains(where: { $0.phase == .active })
                || (state.learning.pendingTimeZoneEffectiveAt.map { $0 <= clock() } ?? false) else { return }
        await perform {
            try await update { [clock] in $0.learning.recover(now: clock(), interrupted: false) }
        }
    }

    private func updateAttempt<T: Sendable>(_ id: UUID, _ body: @Sendable (inout OfficialAttempt) throws -> T) async throws -> T {
        guard let owner = studentID else { throw AppAccessError.denied }
        return try await update { try $0.learning.withAttempt(id, profileID: owner, body) }
    }

    func submit(_ value: String, attempt id: UUID, index: Int) async throws -> OfficialSubmission? {
        let request = UUID()
        return try await updateAttempt(id) { [clock] in try $0.submit(value, at: index, now: clock(), requestID: request) }
    }

    func saveDraft(_ value: String, attempt id: UUID, index: Int) async throws {
        try await updateAttempt(id) {
            guard $0.phase.isUnfinished, !$0.submissionsBlocked, $0.questions.indices.contains(index),
                  !$0.questions[index].isCorrect, $0.allowance(at: index) > 0 else { return }
            try $0.saveDraft(value, at: index)
        }
    }

    func navigate(_ index: Int, from: Int, draft: String, attempt id: UUID) async throws {
        try await updateAttempt(id) {
            if $0.phase == .active && !$0.submissionsBlocked && !$0.questions[from].isCorrect && $0.allowance(at: from) > 0 {
                try $0.saveDraft(draft, at: from)
            }
            try $0.navigate(to: index)
        }
    }

    func pause(_ id: UUID, draft: String, index: Int) async throws {
        try await updateAttempt(id) { [clock] in
            if $0.phase == .active && !$0.submissionsBlocked && !$0.questions[index].isCorrect && $0.allowance(at: index) > 0 { try $0.saveDraft(draft, at: index) }
            try $0.pause(now: clock())
        }
    }

    func resume(_ id: UUID) async throws {
        try await updateAttempt(id) { [clock] in try $0.resume(now: clock()) }
    }

    func finish(_ id: UUID, draft: String, index: Int) async throws {
        try await updateAttempt(id) { [clock] in
            if $0.phase == .active && !$0.submissionsBlocked && !$0.questions[index].isCorrect && $0.allowance(at: index) > 0 { try $0.saveDraft(draft, at: index) }
            try $0.finish(now: clock())
        }
    }

    func importFolder(_ url: URL) async throws {
        guard let role, role == .parent || role == .developer else { throw AppAccessError.denied }
        let validated = try await Task.detached {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return try ContentImporter.validate(folder: url)
        }.value
        guard self.role == role else { throw AppAccessError.denied }
        if role == .developer {
            developerPreview = validated.manifest
            previewAssets = try validated.assetData()
            developerReport = "Structural validation passed. This preview uses scratch data."
            return
        }
        let assets = try validated.assetData()
        try await update {
            try $0.catalog.stage(validated)
            for (digest, bytes) in assets {
                if let existing = $0.assets[digest], existing != bytes { throw AppAccessError.unavailable }
                $0.assets[digest] = bytes
            }
        }
        notice = "Import validated. Review each revision before making it available."
    }

    func recordReview(_ revision: ContentReview, decision: CatalogReviewDecision) async throws {
        let reviewer: ContentReviewer
        switch role {
        case .parent: reviewer = ContentReviewer(id: LocalCredentials.parent, role: .parent)
        case .developer: reviewer = ContentReviewer(id: LocalCredentials.developer, role: .developer)
        default: throw AppAccessError.denied
        }
        try await update {
            try $0.catalog.review(revision.revision, kind: revision.kind, decision: decision, reviewer: reviewer)
        }
    }

    func asset(_ reference: AssetReference) -> Data? {
        guard role != nil else { return nil }
        return (role == .developer ? previewAssets[reference.sha256] : nil) ?? state.assets[reference.sha256]
    }

    func setTimeZone(_ zone: String) async throws {
        guard role == .parent else { throw AppAccessError.denied }
        let now = Date.now
        try await update { try $0.learning.scheduleTimeZone(zone, now: now, role: .parent) }
        notice = "The time zone change takes effect at the next application midnight."
    }

    func exportBackup(password: String, in directory: URL) async throws {
        guard role == .parent else { throw AppAccessError.denied }
        let scoped = directory.startAccessingSecurityScopedResource()
        defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
        let filename = "OlympiadLab-\(Date.now.formatted(.iso8601.year().month().day()))-\(UUID().uuidString.prefix(6)).olympiadbackup"
        let url = directory.appendingPathComponent(filename)
        try await requireStore().exportBackup(to: url, password: password)
        notice = "Encrypted backup saved as \(filename)."
    }

    func restoreBackup(password: String, from url: URL) async throws {
        guard role == .parent else { throw AppAccessError.denied }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let store = try requireStore()
        role = nil
        notice = nil
        let restored = try await store.restoreBackup(from: url, password: password) { state in
            guard state.protectedSetup else { throw AppAccessError.unavailable }
            try state.learning.validate()
            try state.catalog.validate()
            for attempt in state.archivedContestAttempts ?? [] {
                guard state.learning.profiles.contains(where: { $0.id == attempt.profileID }) else { throw AppAccessError.unavailable }
                try attempt.validate()
            }
            let references = state.catalog.problems.flatMap(Self.assetsReferenced)
               + state.learning.attempts.flatMap { $0.problems.flatMap(Self.assetsReferenced) }
            for ref in references {
                guard let bytes = state.assets[ref.sha256], bytes.count == ref.byteCount,
                      SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == ref.sha256 else {
                    throw AppAccessError.unavailable
                }
            }
        }
        state = restored
        notice = "Backup restored. Sign in to access its profiles."
        do {
            try await update { [clock] in $0.learning.recover(now: clock(), interrupted: true) }
        } catch {
            self.error = "The backup was restored. Reopen the app to recover any unfinished tests."
            ready = false
            self.store = nil
        }
    }

    func review(_ id: UUID, owner: UUID, index: Int) -> ReviewRecord? {
        guard role?.permits(profileID: owner) == true else { return nil }
        return try? state.learning.review(for: owner, attemptID: id, index: index)
    }

    func reviewRecords(_ owner: UUID) -> [ReviewRecord] {
        guard role?.permits(profileID: owner) == true else { return [] }
        return state.learning.reviews.filter { $0.profileID == owner }
    }

    func practice(_ input: String, attempt: UUID, index: Int) async throws -> ReviewSubmission {
        guard let owner = studentID else { throw AppAccessError.denied }
        let now = Date.now
        return try await update { try $0.learning.practice(input, profileID: owner, attemptID: attempt, index: index, now: now) }
    }

    func hint(attempt: UUID, index: Int, level: Int) async throws -> String {
        guard let owner = studentID else { throw AppAccessError.denied }
        return try await update {
            try $0.learning.revealHint(profileID: owner, attemptID: attempt, index: index, level: level)
        }
    }

    func reflect(attempt: UUID, index: Int, rating: Int?, mistakes: [MistakeCategory], notes: String) async throws {
        guard let owner = studentID else { throw AppAccessError.denied }
        try await update {
            try $0.learning.saveReflection(profileID: owner, attemptID: attempt, index: index,
                                            rating: rating, mistakes: mistakes, notes: notes)
        }
    }

    func solution(attempt: UUID, index: Int) -> String? {
        guard role == .parent else { return nil }
        return try? state.learning.parentSolution(attemptID: attempt, index: index, role: .parent)
    }

    func mastery(_ owner: UUID, topic: String) -> [MasteryAssessment] {
        guard role?.permits(profileID: owner) == true else { return [] }
        return state.learning.masteryHistory(profileID: owner, topic: topic, through: .now, topics: topics)
    }

    func metrics(_ owner: UUID, period: DateInterval?, grade: Int?, topic: String?, difficulty: Int?) -> ParentMetrics? {
        guard role == .parent else { return nil }
        return state.learning.metrics(profileID: owner, interval: period, grade: grade, topic: topic, difficulty: difficulty)
    }

    func eligibleCount(for owner: UUID) -> Int {
        guard role?.permits(profileID: owner) == true,
              let grade = profiles.first(where: { $0.id == owner })?.grade else { return 0 }
        let count = state.learning.settings(for: owner).questionCount
        return state.catalog.approvedTests.count { $0.grades.contains(grade) && $0.problems.count == count }
    }

    func runDeveloperChecks(minutes: Int) async throws {
        guard role == .developer, let sample = developerPreview,
              let test = sample.tests.first, let grade = test.grades.first, !test.problems.isEmpty else {
            throw AppAccessError.unavailable
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("olympiad-scratch-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let scratch = try SQLiteStore(root: temp, initial: LearningState())
        let profile = StudentProfile(name: "Synthetic student", grade: grade)
        let now = Date.now
        let result = try await scratch.update { state -> OfficialResult? in
            try state.saveProfile(profile, role: .parent)
            let settings = TestSettings(questionCount: test.problems.count, durationMinutes: minutes)
            try state.saveSettings(settings, profileID: profile.id, role: .parent)
            let id = try state.start(profileID: profile.id, requestID: UUID(), tests: sample.tests,
                                     problems: sample.problems, now: now)
            return try state.withAttempt(id, profileID: profile.id) { attempt in
                try attempt.pause(now: now.addingTimeInterval(5))
                let paused = attempt.remaining(at: now)
                let recovered = now.addingTimeInterval(3600)
                attempt.recover(now: recovered, interrupted: true)
                try attempt.resume(now: recovered)
                guard attempt.remaining(at: recovered) == paused else { throw AppAccessError.unavailable }
                for (index, problem) in attempt.problems.enumerated() {
                    if let answer = problem.rule.correctChoiceID ?? problem.rule.accepted.first {
                        _ = try attempt.submit(answer, at: index, now: recovered)
                    }
                }
                try attempt.finish(now: recovered)
                return attempt.result
            }
        }
        let persisted = try await scratch.read()
        let migrated = try await SQLiteStore<LearningState>.rehearseMigration(
            in: FileManager.default.temporaryDirectory, sample: persisted
        )
        guard migrated == persisted else { throw AppAccessError.unavailable }
        let score = result.map { "\($0.correctCount)/\($0.questionCount), \($0.badges.count) badges" } ?? "ungraded"
        developerReport = "Scratch verification: \(persisted.attempts.count) saved attempt, \(score). Pause, interruption, and a verified scratch migration passed."
    }

    private nonisolated static func assetsReferenced(_ problem: ProblemRevision) -> [AssetReference] {
        problem.figures + problem.options.compactMap(\.figure)
            + (problem.blocks ?? []).compactMap(\.figure) + (problem.solutionBlocks ?? []).compactMap(\.figure)
    }
}
