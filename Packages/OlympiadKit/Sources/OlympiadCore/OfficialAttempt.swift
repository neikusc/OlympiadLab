import Foundation

public enum AttemptPhase: String, Codable, Equatable, Sendable {
    case active, paused, finalized, closedUngraded

    public var isUnfinished: Bool { self == .active || self == .paused }
}

public enum FinalizationCause: String, Codable, Equatable, Sendable {
    case studentFinished, expired, allSolved
}

public enum BadgeKind: String, Codable, CaseIterable, Equatable, Sendable, Identifiable {
    case copper, silver, gold

    public var id: String { rawValue }

    public func threshold(_ settings: TestSettings) -> Int {
        switch self {
        case .copper: settings.copper
        case .silver: settings.silver
        case .gold: settings.gold
        }
    }

    public func isAvailable(questionCount: Int, settings: TestSettings) -> Bool {
        questionCount >= threshold(settings) && (self != .gold || questionCount >= 20)
    }

    public func isEarned(questions: [AttemptQuestion], settings: TestSettings) -> Bool {
        guard isAvailable(questionCount: questions.count, settings: settings) else { return false }
        let count = threshold(settings)
        if self == .copper { return questions.prefix(count).allSatisfy(\.isCorrect) }
        return questions.count(where: \.isCorrect) >= count
    }
}

public struct OfficialSubmission: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let answer: String
    public let correct: Bool
    public let submittedAt: Date
    public let ordinal: Int
}

public struct AttemptQuestion: Codable, Equatable, Sendable {
    public fileprivate(set) var draft: String = ""
    public fileprivate(set) var submissions: [OfficialSubmission] = []

    public var isCorrect: Bool { submissions.contains(where: \.correct) }
    public var isAttempted: Bool { !submissions.isEmpty }
    public var solvedFirst: Bool { submissions.first?.correct == true }
}

public struct OfficialResult: Codable, Equatable, Sendable {
    public let correctCount: Int
    public let questionCount: Int
    public let badges: [BadgeKind]
    public let gradedAt: Date
    public let cause: FinalizationCause

    public var score: Double { Double(correctCount) / Double(questionCount) }
}

public struct TimingEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case paused, resumed, clockAdjusted, closed
    }

    public let kind: Kind
    public let date: Date
    public let remaining: TimeInterval
}

public struct OfficialAttempt: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let profileID: UUID
    public let test: TestRevision
    public let problems: [ProblemRevision]
    public let settings: TestSettings
    public let grade: Int
    public let startedAt: Date
    public let quotaDay: String
    public let topicTaxonomy: [Topic]?
    public private(set) var deadline: Date
    public private(set) var phase: AttemptPhase = .active
    public private(set) var questions: [AttemptQuestion]
    public private(set) var result: OfficialResult?
    public private(set) var cursor: Int = 0
    public private(set) var lastObservedWallTime: Date
    public private(set) var events: [TimingEvent] = []
    public private(set) var pausedRemaining: TimeInterval?
    public private(set) var submissionsBlocked = false

    public init(id: UUID = UUID(), profileID: UUID, test: TestRevision, problems: [ProblemRevision],
                settings: TestSettings, grade: Int, startedAt: Date, quotaDay: String = "",
                topicTaxonomy: [Topic]? = nil) throws {
        try settings.validate()
        guard (3...8).contains(grade), test.grades.contains(grade),
              problems.count == settings.questionCount, problems.map(\.reference) == test.problems,
              Set(problems.map(\.id)).count == problems.count,
              problems.allSatisfy({ $0.grades.contains(grade) }) else { throw LearningError.unavailable }
        self.id = id
        self.profileID = profileID
        self.test = test
        self.problems = problems
        self.settings = settings
        self.grade = grade
        self.startedAt = startedAt
        self.quotaDay = quotaDay
        self.topicTaxonomy = topicTaxonomy
        self.deadline = startedAt.addingTimeInterval(Double(settings.durationMinutes) * 60)
        self.lastObservedWallTime = startedAt
        self.questions = Array(repeating: AttemptQuestion(), count: problems.count)
    }

    public var answeredCount: Int { questions.count(where: \.isAttempted) }
    public var correctCount: Int { questions.count(where: \.isCorrect) }
    public var achievableBadges: [BadgeKind] {
        BadgeKind.allCases.filter { $0.isAvailable(questionCount: questions.count, settings: settings) }
    }

    public var earnedBadges: [BadgeKind] {
        BadgeKind.allCases.filter { $0.isEarned(questions: questions, settings: settings) }
    }

    public func allowance(at index: Int) -> Int {
        guard questions.indices.contains(index) else { return 0 }
        let limit = problems[index].rule.kind == .singleChoice ? 1 : settings.numericLimit
        return max(0, limit - questions[index].submissions.count)
    }

    public func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .active: max(0, deadline.timeIntervalSince(now))
        case .paused: pausedRemaining ?? 0
        case .finalized, .closedUngraded: 0
        }
    }

    public mutating func recover(now: Date, interrupted: Bool = false) {
        switch phase {
        case .active:
            if interrupted && !settings.allowResume { submissionsBlocked = true }
            if now < lastObservedWallTime {
                let ceiling = min(45, Double(settings.durationMinutes)) * 60
                let shifted = min(ceiling, max(0, deadline.timeIntervalSince(now)))
                deadline = now.addingTimeInterval(shifted)
                events.append(TimingEvent(kind: .clockAdjusted, date: now, remaining: shifted))
            }
            lastObservedWallTime = now
            if now >= deadline { finalize(cause: .expired, at: deadline) }
        case .paused:
            if interrupted && !settings.allowResume {
                phase = .closedUngraded
                events.append(TimingEvent(kind: .closed, date: now, remaining: pausedRemaining ?? 0))
                pausedRemaining = nil
            }
        case .finalized, .closedUngraded:
            break
        }
    }

    @discardableResult
    public mutating func submit(_ input: String, at index: Int, now: Date,
                                requestID: UUID = UUID()) throws -> OfficialSubmission? {
        guard questions.indices.contains(index) else { throw LearningError.invalidQuestion }
        if let existing = questions[index].submissions.first(where: { $0.id == requestID }) {
            return existing
        }
        guard !questions.contains(where: { $0.submissions.contains(where: { $0.id == requestID }) }) else {
            throw LearningError.invalidState
        }
        recover(now: now)
        if result?.cause == .expired { return nil }
        guard phase == .active, !submissionsBlocked else { throw LearningError.invalidState }
        guard allowance(at: index) > 0 else { throw LearningError.submissionLimit }
        guard !questions[index].isCorrect else { throw LearningError.alreadySolved }

        let correct = try problems[index].grade(input)
        let accepted = OfficialSubmission(id: requestID, answer: input.trimmingCharacters(in: .whitespacesAndNewlines),
                                          correct: correct, submittedAt: now, ordinal: questions[index].submissions.count + 1)
        questions[index].submissions.append(accepted)
        questions[index].draft = ""
        if questions.allSatisfy(\.isCorrect) { finalize(cause: .allSolved, at: now) }
        return accepted
    }

    public mutating func saveDraft(_ input: String, at index: Int) throws {
        guard questions.indices.contains(index) else { throw LearningError.invalidQuestion }
        guard phase.isUnfinished, !submissionsBlocked else { throw LearningError.invalidState }
        guard allowance(at: index) > 0, !questions[index].isCorrect else { throw LearningError.submissionLimit }
        if problems[index].rule.kind == .singleChoice,
           !input.isEmpty, !problems[index].options.contains(where: { $0.id == input }) {
            throw LearningError.invalidAnswer
        }
        questions[index].draft = input
    }

    public mutating func navigate(to index: Int) throws {
        guard questions.indices.contains(index) else { throw LearningError.invalidQuestion }
        cursor = index
    }

    public mutating func pause(now: Date) throws {
        guard phase == .active, settings.allowPause, !submissionsBlocked else { throw LearningError.invalidState }
        recover(now: now)
        guard phase == .active else { return }
        let remainingTime = remaining(at: now)
        pausedRemaining = remainingTime
        phase = .paused
        events.append(TimingEvent(kind: .paused, date: now, remaining: remainingTime))
    }

    public mutating func resume(now: Date) throws {
        guard phase == .paused, let pausedRemaining else { throw LearningError.invalidState }
        phase = .active
        lastObservedWallTime = now
        deadline = now.addingTimeInterval(pausedRemaining)
        events.append(TimingEvent(kind: .resumed, date: now, remaining: pausedRemaining))
        self.pausedRemaining = nil
    }

    public mutating func finish(now: Date) throws {
        if phase == .finalized { return }
        guard phase.isUnfinished, !submissionsBlocked else { throw LearningError.invalidState }
        recover(now: now)
        if phase.isUnfinished { finalize(cause: .studentFinished, at: now) }
    }

    private mutating func finalize(cause: FinalizationCause, at date: Date) {
        guard phase.isUnfinished else { return }
        result = OfficialResult(correctCount: correctCount, questionCount: questions.count,
                                badges: earnedBadges, gradedAt: date, cause: cause)
        phase = .finalized
        pausedRemaining = nil
    }
}

extension OfficialAttempt {
    func validateRecord() throws {
        try settings.validate()
        guard (3...8).contains(grade), test.grades.contains(grade),
              problems.count == settings.questionCount, problems.map(\.reference) == test.problems,
              Set(problems.map(\.id)).count == problems.count,
              problems.allSatisfy({ $0.grades.contains(grade) }),
              questions.count == problems.count, questions.indices.contains(cursor),
              (phase == .finalized) == (result != nil), (phase == .paused) == (pausedRemaining != nil),
              [startedAt, deadline, lastObservedWallTime].allSatisfy({ $0.timeIntervalSinceReferenceDate.isFinite }) else {
            throw LearningError.invalidState
        }
        if let pausedRemaining, !pausedRemaining.isFinite || pausedRemaining < 0 {
            throw LearningError.invalidState
        }
        var acceptedIDs = Set<UUID>()
        for (problem, question) in zip(problems, questions) {
            try problem.rule.validate(choiceIDs: problem.options.map(\.id))
            let limit = problem.rule.kind == .singleChoice ? 1 : settings.numericLimit
            guard question.submissions.count <= limit else { throw LearningError.invalidState }
            for (index, submission) in question.submissions.enumerated() {
                guard submission.ordinal == index + 1, acceptedIDs.insert(submission.id).inserted,
                      submission.correct == (try problem.grade(submission.answer)) else {
                    throw LearningError.invalidState
                }
            }
        }
        if let result,
           result.correctCount != correctCount || result.questionCount != questions.count ||
            result.badges != earnedBadges || !result.gradedAt.timeIntervalSinceReferenceDate.isFinite {
            throw LearningError.invalidState
        }
    }
}
