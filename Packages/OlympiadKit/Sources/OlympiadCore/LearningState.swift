import Foundation

public enum MistakeCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case careless = "Careless mistake"
    case calculation = "Arithmetic or calculation error"
    case question = "Misunderstood the question"
    case concept = "Misunderstood a mathematical concept"
    case strategy = "Incorrect problem-solving strategy"
    case reasoning = "Incomplete reasoning"
    case time = "Ran out of time"
    case unknown = "Did not know how to solve the problem"
    case other = "Other"

    public var id: String { rawValue }
}

public struct ReviewSubmission: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let answer: String
    public let correct: Bool
    public let assisted: Bool
    public let submittedAt: Date
}

public struct ReviewRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: String { "\(attemptID.uuidString)/\(questionIndex)" }
    public let profileID: UUID
    public let attemptID: UUID
    public let questionIndex: Int
    public fileprivate(set) var submissions: [ReviewSubmission] = []
    public fileprivate(set) var hintLevels: [Int] = []
    public fileprivate(set) var rating: Int?
    public fileprivate(set) var mistakes: [MistakeCategory] = []
    public fileprivate(set) var notes: String = ""
    public fileprivate(set) var updatedAt: Date?
}

public struct LearningState: Codable, Equatable, Sendable {
    public private(set) var timeZoneID: String
    public private(set) var pendingTimeZoneID: String?
    public private(set) var pendingTimeZoneEffectiveAt: Date?
    public private(set) var lastTimeZoneChangeAt: Date?
    public var profiles: [StudentProfile]
    public var settings: [UUID: TestSettings]
    public var attempts: [OfficialAttempt]
    public var reviews: [ReviewRecord]
    public private(set) var recordedMastery: [MasterySnapshot]?

    public init(timeZoneID: String = TimeZone.current.identifier) {
        self.timeZoneID = TimeZone(identifier: timeZoneID)?.identifier ?? "UTC"
        self.profiles = []
        self.settings = [:]
        self.attempts = []
        self.reviews = []
    }

    public func settings(for profileID: UUID) -> TestSettings {
        settings[profileID] ?? TestSettings()
    }

    public mutating func saveProfile(_ profile: StudentProfile, role: LearningRole) throws {
        try profile.validate()
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            guard role.permits(profileID: profile.id),
                  role == .parent || profiles[index].grade == profile.grade else { throw LearningError.unauthorized }
            profiles[index] = profile
        } else {
            guard role == .parent || (role == .student(profile.id) && profile.grade == nil) else {
                throw LearningError.unauthorized
            }
            profiles.append(profile)
        }
    }

    public mutating func saveSettings(_ configuration: TestSettings, profileID: UUID,
                                      role: LearningRole) throws {
        guard role == .parent else { throw LearningError.unauthorized }
        guard profiles.contains(where: { $0.id == profileID }) else { throw LearningError.notFound }
        try configuration.validate()
        settings[profileID] = configuration
    }

    public mutating func scheduleTimeZone(_ id: String, now: Date, role: LearningRole) throws {
        guard role == .parent else { throw LearningError.unauthorized }
        guard let zone = TimeZone(identifier: id) else { throw LearningError.invalidSettings }
        applyPendingTimeZone(now: now)
        if timeZoneID == zone.identifier {
            pendingTimeZoneID = nil
            pendingTimeZoneEffectiveAt = nil
            return
        }
        guard let midnight = calendar.dateInterval(of: .day, for: now)?.end else {
            throw LearningError.invalidSettings
        }
        pendingTimeZoneID = zone.identifier
        pendingTimeZoneEffectiveAt = midnight
    }

    public var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID) ?? .gmt
        return calendar
    }

    public func quotaDate(for date: Date) -> String {
        let fields = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", fields.year ?? 0, fields.month ?? 0, fields.day ?? 0)
    }

    private mutating func applyPendingTimeZone(now: Date) {
        guard let id = pendingTimeZoneID, let effectiveAt = pendingTimeZoneEffectiveAt,
              now >= effectiveAt else { return }
        timeZoneID = id
        lastTimeZoneChangeAt = effectiveAt
        pendingTimeZoneID = nil
        pendingTimeZoneEffectiveAt = nil
    }

    public mutating func start(profileID: UUID, requestID: UUID, tests: [TestRevision],
                               problems: [ProblemRevision], now: Date, topics: [Topic]? = nil) throws -> UUID {
        if let attempt = attempts.first(where: { $0.id == requestID }) {
            guard attempt.profileID == profileID else { throw LearningError.unauthorized }
            return attempt.id
        }
        guard let profile = profiles.first(where: { $0.id == profileID }) else { throw LearningError.notFound }
        guard let grade = profile.grade, (3...8).contains(grade) else { throw LearningError.invalidGrade }
        recover(now: now)
        let history = attempts.filter { $0.profileID == profileID }
        guard !history.contains(where: { $0.phase.isUnfinished }) else { throw LearningError.attemptInProgress }
        let day = quotaDate(for: now)
        let settings = settings(for: profileID)
        try settings.validate()
        guard !history.contains(where: { $0.quotaDay > day }) else { throw LearningError.quotaReached }
        let starts = history.filter { $0.quotaDay == day }
        if let lastTimeZoneChangeAt,
           starts.contains(where: { $0.startedAt < lastTimeZoneChangeAt }) {
            throw LearningError.quotaReached
        }
        guard starts.count < settings.dailyLimit else { throw LearningError.quotaReached }
        let selection = try TestSelection.select(
            tests: tests, problems: problems, grade: grade, settings: settings, history: history
        )
        let attempt = try OfficialAttempt(id: requestID, profileID: profileID, test: selection.0, problems: selection.1,
                                          settings: settings, grade: grade, startedAt: now, quotaDay: day, topicTaxonomy: topics)
        attempts.append(attempt)
        return attempt.id
    }

    public mutating func start(profileID: UUID, requestID: UUID,
                               catalog: some OfficialCatalogReading, now: Date) throws -> UUID {
        try start(profileID: profileID, requestID: requestID, tests: catalog.approvedTests,
                  problems: catalog.approvedProblems, now: now, topics: catalog.topics)
    }

    @discardableResult
    public mutating func withAttempt<T>(_ id: UUID, profileID: UUID,
                                        _ operation: (inout OfficialAttempt) throws -> T) throws -> T {
        guard let index = attempts.firstIndex(where: { $0.id == id }) else { throw LearningError.notFound }
        guard attempts[index].profileID == profileID else { throw LearningError.unauthorized }
        let wasFinalized = attempts[index].result != nil
        let value = try operation(&attempts[index])
        if !wasFinalized { recordMastery(for: attempts[index]) }
        return value
    }

    public mutating func recover(now: Date, interrupted: Bool = false) {
        applyPendingTimeZone(now: now)
        for index in attempts.indices where attempts[index].phase.isUnfinished {
            attempts[index].recover(now: now, interrupted: interrupted)
            recordMastery(for: attempts[index])
        }
    }

    private mutating func recordMastery(for attempt: OfficialAttempt) {
        guard let date = attempt.result?.gradedAt else { return }
        let taxonomy = attempt.topicTaxonomy ?? Topic.mathematics
        var relevant = Set(attempt.problems.flatMap(\.topics))
        for _ in taxonomy.indices {
            let ancestors = Set(taxonomy.filter { relevant.contains($0.id) }.compactMap(\.parentID))
            guard !ancestors.isSubset(of: relevant) else { break }
            relevant.formUnion(ancestors)
        }
        let records = relevant.sorted().map { topic in
            MasterySnapshot(profileID: attempt.profileID, attemptID: attempt.id,
                            assessment: mastery(profileID: attempt.profileID, topic: topic, at: date, topics: taxonomy))
        }
        recordedMastery = (recordedMastery ?? []) + records
    }

    public func review(for profileID: UUID, attemptID: UUID, index: Int) throws -> ReviewRecord {
        _ = try finalizedAttempt(for: profileID, attemptID: attemptID, index: index)
        return reviews.first(where: { $0.attemptID == attemptID && $0.questionIndex == index }) ??
            ReviewRecord(profileID: profileID, attemptID: attemptID, questionIndex: index)
    }

    @discardableResult
    public mutating func practice(_ input: String, profileID: UUID, attemptID: UUID, index: Int,
                                  now: Date) throws -> ReviewSubmission {
        let attempt = try finalizedAttempt(for: profileID, attemptID: attemptID, index: index)
        var record = try review(for: profileID, attemptID: attemptID, index: index)
        let correct = try attempt.problems[index].grade(input)
        let submission = ReviewSubmission(id: UUID(), answer: input, correct: correct,
                                          assisted: !record.hintLevels.isEmpty, submittedAt: now)
        record.submissions.append(submission)
        record.updatedAt = now
        upsert(record)
        return submission
    }

    @discardableResult
    public mutating func revealHint(profileID: UUID, attemptID: UUID, index: Int, level: Int,
                                     now: Date = Date()) throws -> String {
        let attempt = try finalizedAttempt(for: profileID, attemptID: attemptID, index: index)
        let current = settings(for: profileID)
        let hints = attempt.problems[index].hints
        guard current.reviewHints, attempt.questions.allSatisfy(\.isAttempted),
              level >= 1, level <= current.hintLevels, level <= hints.count else {
            throw LearningError.hintsUnavailable
        }
        var record = try review(for: profileID, attemptID: attemptID, index: index)
        guard level <= (record.hintLevels.max() ?? 0) + 1 else { throw LearningError.hintsUnavailable }
        if !record.hintLevels.contains(level) {
            record.hintLevels.append(level)
            record.updatedAt = now
            upsert(record)
        }
        return hints[level - 1]
    }

    public mutating func saveReflection(profileID: UUID, attemptID: UUID, index: Int, rating: Int?,
                                        mistakes: [MistakeCategory], notes: String, now: Date = Date()) throws {
        let attempt = try finalizedAttempt(for: profileID, attemptID: attemptID, index: index)
        guard rating.map({ (1...5).contains($0) }) ?? true else { throw LearningError.invalidSettings }
        if !mistakes.isEmpty || !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard attempt.questions[index].submissions.contains(where: { !$0.correct }) else {
                throw LearningError.invalidState
            }
        }
        var record = try review(for: profileID, attemptID: attemptID, index: index)
        record.rating = rating
        record.mistakes = MistakeCategory.allCases.filter { mistakes.contains($0) }
        record.notes = notes
        record.updatedAt = now
        upsert(record)
    }

    public func parentSolution(attemptID: UUID, index: Int, role: LearningRole) throws -> String {
        guard role == .parent else { throw LearningError.unauthorized }
        guard let attempt = attempts.first(where: { $0.id == attemptID }) else { throw LearningError.notFound }
        guard settings(for: attempt.profileID).parentSolutions else { throw LearningError.unauthorized }
        return try finalizedAttempt(for: attempt.profileID, attemptID: attemptID, index: index).problems[index].solution
    }

    private func finalizedAttempt(for profileID: UUID, attemptID: UUID, index: Int) throws -> OfficialAttempt {
        guard let attempt = attempts.first(where: { $0.id == attemptID }) else { throw LearningError.notFound }
        guard attempt.profileID == profileID else { throw LearningError.unauthorized }
        guard attempt.phase == .finalized else { throw LearningError.invalidState }
        guard attempt.questions.indices.contains(index) else { throw LearningError.invalidQuestion }
        return attempt
    }

    private mutating func upsert(_ record: ReviewRecord) {
        if let index = reviews.firstIndex(where: { $0.id == record.id }) {
            reviews[index] = record
        } else {
            reviews.append(record)
        }
    }
}

public enum TestSelection {
    public static func select(tests: [TestRevision], problems: [ProblemRevision], grade: Int,
                              settings: TestSettings, history: [OfficialAttempt]) throws
        -> (TestRevision, [ProblemRevision]) {
        let completed = Set(history.filter { $0.phase == .finalized }.map { $0.test.id })
        var byReference: [ContentRef: ProblemRevision] = [:]
        for problem in problems {
            if let existing = byReference[problem.reference], existing != problem { throw LearningError.invalidSettings }
            byReference[problem.reference] = problem
        }

        let candidates = tests.compactMap { test -> (TestRevision, [ProblemRevision])? in
            guard test.grades.contains(grade), test.problems.count == settings.questionCount,
                  settings.allowRepeats || !completed.contains(test.id),
                  Set(test.problems.map(\.id)).count == test.problems.count else { return nil }
            let resolved = test.problems.compactMap { byReference[$0] }
            guard resolved.count == test.problems.count,
                  resolved.allSatisfy({ $0.grades.contains(grade) }) else { return nil }
            return (test, resolved)
        }.sorted { left, right in
            (left.0.folderID, left.0.id, -left.0.revision) < (right.0.folderID, right.0.id, -right.0.revision)
        }

        if let previous = history.last?.test.folderID,
           let next = candidates.first(where: { $0.0.folderID > previous }) { return next }
        guard let first = candidates.first else { throw LearningError.unavailable }
        return first
    }
}

extension LearningState {
    public func validate() throws {
        let profileIDs = Set(profiles.map(\.id))
        guard profileIDs.count == profiles.count,
              Set(attempts.map(\.id)).count == attempts.count,
              Set(reviews.map(\.id)).count == reviews.count,
              TimeZone(identifier: timeZoneID) != nil,
              (pendingTimeZoneEffectiveAt != nil) == (pendingTimeZoneID != nil),
              Set(settings.keys).isSubset(of: profileIDs) else { throw LearningError.invalidState }
        if let pendingTimeZoneID, TimeZone(identifier: pendingTimeZoneID) == nil {
            throw LearningError.invalidState
        }
        for profile in profiles { try profile.validate() }
        for configuration in settings.values { try configuration.validate() }

        var unfinishedOwners = Set<UUID>()
        let indexedAttempts = Dictionary(uniqueKeysWithValues: attempts.map { ($0.id, $0) })
        for attempt in attempts {
            guard profileIDs.contains(attempt.profileID) else { throw LearningError.invalidState }
            if attempt.phase.isUnfinished, !unfinishedOwners.insert(attempt.profileID).inserted {
                throw LearningError.invalidState
            }
            try attempt.validateRecord()
        }
        for record in reviews {
            guard let attempt = indexedAttempts[record.attemptID], attempt.profileID == record.profileID,
                  attempt.phase == .finalized, attempt.problems.indices.contains(record.questionIndex),
                  record.rating.map({ (1...5).contains($0) }) ?? true else { throw LearningError.invalidState }
            let problem = attempt.problems[record.questionIndex]
            guard record.hintLevels == Array(1..<(record.hintLevels.count + 1)),
                  record.hintLevels.count <= problem.hints.count else { throw LearningError.invalidState }
            for response in record.submissions where response.correct != (try problem.grade(response.answer)) {
                throw LearningError.invalidState
            }
        }
        for snapshot in recordedMastery ?? [] {
            guard let attempt = indexedAttempts[snapshot.attemptID], attempt.profileID == snapshot.profileID,
                  attempt.result?.gradedAt == snapshot.assessment.evaluatedAt else {
                throw LearningError.invalidState
            }
        }
    }
}
