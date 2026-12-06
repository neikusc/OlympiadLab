import Foundation

public enum MasteryLevel: String, Codable, CaseIterable, Sendable {
    case notYetAssessed = "Not Yet Assessed"
    case needsPractice = "Needs Practice"
    case developing = "Developing"
    case proficient = "Proficient"
    case mastered = "Mastered"
}

public struct MasteryAssessment: Codable, Equatable, Sendable {
    public let topic: String
    public let evaluatedAt: Date
    public let windowStart: Date
    public let problemCount: Int
    public let testCount: Int
    public let correctCount: Int
    public let firstSubmissionSolves: Int
    public let laterSolves: Int
    public let halfPoints: Int
    public let level: MasteryLevel

    public var share: Double? {
        problemCount == 0 ? nil : Double(halfPoints) / Double(2 * problemCount)
    }

    public var successRate: Double? {
        problemCount == 0 ? nil : Double(correctCount) / Double(problemCount)
    }
}

public struct MasterySnapshot: Codable, Equatable, Sendable {
    public let profileID: UUID
    public let attemptID: UUID
    public let assessment: MasteryAssessment
}

public struct ParentMetrics: Equatable, Sendable {
    public let started: Int
    public let finalized: Int
    public let attempted: Int
    public let solved: Int
    public let firstSubmissionSolves: Int
    public let assigned: Int
    public let submissions: Int
    public let activeSeconds: TimeInterval
    public let hintsUsed: Int

    public var accuracy: Double? { Self.ratio(solved, attempted) }
    public var testScore: Double? { Self.ratio(solved, assigned) }
    public var firstAttemptAccuracy: Double? { Self.ratio(firstSubmissionSolves, attempted) }
    public var completionRate: Double? { Self.ratio(finalized, started) }
    public var averageSubmissions: Double? { Self.ratio(submissions, attempted) }

    private static func ratio(_ numerator: Int, _ denominator: Int) -> Double? {
        denominator == 0 ? nil : Double(numerator) / Double(denominator)
    }
}

extension LearningState {
    public func mastery(profileID: UUID, topic: String, at date: Date,
                        topics: [Topic] = Topic.mathematics) -> MasteryAssessment {
        let lower = calendar.date(byAdding: .day, value: -90, to: date) ?? date
        let eligible = attempts.filter { attempt in
            guard let result = attempt.result else { return false }
            return attempt.profileID == profileID && (lower...date).contains(result.gradedAt)
        }.sorted { left, right in
            (left.result?.gradedAt ?? left.startedAt, left.id.uuidString) <
                (right.result?.gradedAt ?? right.startedAt, right.id.uuidString)
        }

        var problems: Set<String> = []
        var testIDs: Set<UUID> = []
        var firstSolves = 0
        var laterSolves = 0
        for attempt in eligible {
            let taxonomy = attempt.topicTaxonomy ?? topics
            var applicable = Set([topic])
            for _ in taxonomy.indices {
                let children = Set(taxonomy.filter { $0.parentID.map(applicable.contains) ?? false }.map(\.id))
                guard !children.isSubset(of: applicable) else { break }
                applicable.formUnion(children)
            }
            for (problem, question) in zip(attempt.problems, attempt.questions) {
                guard question.isAttempted, !applicable.isDisjoint(with: problem.topics),
                      problems.insert(problem.id).inserted else { continue }
                testIDs.insert(attempt.id)
                if question.solvedFirst { firstSolves += 1 }
                else if question.isCorrect { laterSolves += 1 }
            }
        }

        let points = firstSolves * 2 + laterSolves
        let maximum = problems.count * 2
        let level: MasteryLevel
        if problems.count < 10 || testIDs.count < 3 { level = .notYetAssessed }
        else if points * 100 >= maximum * 90 { level = .mastered }
        else if points * 100 >= maximum * 75 { level = .proficient }
        else if points * 100 >= maximum * 60 { level = .developing }
        else { level = .needsPractice }

        return MasteryAssessment(topic: topic, evaluatedAt: date, windowStart: lower,
                                 problemCount: problems.count, testCount: testIDs.count,
                                 correctCount: firstSolves + laterSolves, firstSubmissionSolves: firstSolves,
                                 laterSolves: laterSolves, halfPoints: points, level: level)
    }

    public func masteryHistory(profileID: UUID, topic: String, through date: Date,
                               topics: [Topic] = Topic.mathematics) -> [MasteryAssessment] {
        let prior = (recordedMastery ?? []).filter {
            $0.profileID == profileID && $0.assessment.topic == topic && $0.assessment.evaluatedAt <= date
        }
        let savedDates = Set(prior.map { $0.assessment.evaluatedAt })
        let dates = Set(attempts.filter { $0.profileID == profileID }
            .compactMap { $0.result?.gradedAt }.filter { $0 <= date })
        let inferred = dates.union([date]).subtracting(savedDates).map {
            mastery(profileID: profileID, topic: topic, at: $0, topics: topics)
        }
        return (prior.map(\.assessment) + inferred).sorted { $0.evaluatedAt < $1.evaluatedAt }
    }

    public func metrics(profileID: UUID, interval: DateInterval? = nil, grade: Int? = nil,
                        topic: String? = nil, difficulty: Int? = nil) -> ParentMetrics {
        func inPeriod(_ date: Date) -> Bool {
            guard let interval else { return true }
            return interval.start <= date && date < interval.end
        }
        func matchesProblem(_ problem: ProblemRevision) -> Bool {
            (topic.map(problem.topics.contains) ?? true) && (difficulty.map { $0 == problem.difficulty } ?? true)
        }
        let profileAttempts = attempts.filter { attempt in
            attempt.profileID == profileID && (grade.map { $0 == attempt.grade } ?? true) &&
                attempt.problems.contains(where: matchesProblem)
        }
        let cohort = profileAttempts.filter { inPeriod($0.startedAt) }
        let graded = profileAttempts.filter { $0.result.map { inPeriod($0.gradedAt) } ?? false }
        let eligible = graded.flatMap { attempt in
            zip(attempt.problems, attempt.questions).compactMap { matchesProblem($0.0) ? $0.1 : nil }
        }
        let acceptedHints = reviews.filter { review in
            guard review.profileID == profileID,
                  let attempt = graded.first(where: { $0.id == review.attemptID }),
                  attempt.problems.indices.contains(review.questionIndex) else { return false }
            return matchesProblem(attempt.problems[review.questionIndex])
        }.reduce(0) { $0 + $1.hintLevels.count }

        return ParentMetrics(started: cohort.count, finalized: cohort.count(where: { $0.phase == .finalized }),
                             attempted: eligible.count(where: \.isAttempted), solved: eligible.count(where: \.isCorrect),
                             firstSubmissionSolves: eligible.count(where: \.solvedFirst), assigned: eligible.count,
                             submissions: eligible.reduce(0) { $0 + $1.submissions.count },
                             activeSeconds: graded.reduce(0) { $0 + $1.reportedActiveSeconds },
                             hintsUsed: acceptedHints)
    }
}

extension OfficialAttempt {
    public var reportedActiveSeconds: TimeInterval {
        guard let result else { return 0 }
        var pause: Date?
        var pausedDuration: TimeInterval = 0
        for event in events {
            if event.kind == .paused { pause = event.date }
            if event.kind == .resumed, let beginning = pause {
                pausedDuration += max(0, event.date.timeIntervalSince(beginning))
                pause = nil
            }
        }
        if let pause { pausedDuration += max(0, result.gradedAt.timeIntervalSince(pause)) }
        return max(0, min(Double(settings.durationMinutes) * 60,
                          result.gradedAt.timeIntervalSince(startedAt) - pausedDuration))
    }
}
