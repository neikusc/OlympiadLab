import Foundation
import Testing
@testable import OlympiadCore

@Test func badgesUseOrderedCopperAndExactGoldAvailability() throws {
    let now = DomainFixtures.clock
    let problems = (0..<20).map { DomainFixtures.problem("p-\($0)") }
    var full = try DomainFixtures.attempt(problems: problems)
    for index in problems.indices {
        try full.submit("4", at: index, now: now)
    }
    #expect(full.result?.badges == [.copper, .silver, .gold])
    let result = full.result
    try full.finish(now: now.addingTimeInterval(100))
    #expect(full.result == result)

    var short = try DomainFixtures.attempt(problems: Array(problems.dropLast()))
    for index in 1..<19 { try short.submit("4", at: index, now: now) }
    try short.finish(now: now)
    #expect(short.result?.badges == [.silver])
    #expect(!short.achievableBadges.contains(.gold))
}

@Test func reviewHintsRatingsAndMistakesDoNotRewriteOfficialEvidence() throws {
    let now = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("review")])
    try attempt.submit("3", at: 0, now: now)
    try attempt.finish(now: now)
    let immutable = attempt.result
    let profileID = attempt.profileID
    let attemptID = attempt.id
    var state = LearningState(timeZoneID: "UTC")
    state.attempts.append(attempt)
    #expect(throws: LearningError.hintsUnavailable) {
        try state.revealHint(profileID: profileID, attemptID: attemptID, index: 0, level: 2)
    }
    #expect(try state.revealHint(profileID: profileID, attemptID: attemptID, index: 0, level: 1) == "Start at two.")
    for _ in 0..<6 {
        #expect(try state.practice("4", profileID: profileID, attemptID: attemptID, index: 0, now: now).assisted)
    }
    try state.saveReflection(profileID: profileID, attemptID: attemptID, index: 0, rating: 4,
                             mistakes: [.careless, .calculation], notes: "I added one instead of two.", now: now)
    let review = try state.review(for: profileID, attemptID: attemptID, index: 0)
    #expect(review.rating == 4)
    #expect(review.mistakes.count == 2)
    #expect(review.submissions.count == 6)
    #expect(state.attempts.first?.result == immutable)
    #expect(throws: LearningError.unauthorized) {
        try state.parentSolution(attemptID: attemptID, index: 0, role: .student(profileID))
    }
    #expect(try state.parentSolution(attemptID: attemptID, index: 0, role: .parent) == "Two more than two is four.")
}

@Test func skippedProblemsAreReviewableButKeepHintsLocked() throws {
    let now = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("skipped")])
    try attempt.finish(now: now)
    var state = LearningState(timeZoneID: "UTC")
    state.attempts.append(attempt)
    #expect(try state.practice("4", profileID: attempt.profileID, attemptID: attempt.id, index: 0, now: now).correct)
    #expect(throws: LearningError.hintsUnavailable) {
        try state.revealHint(profileID: attempt.profileID, attemptID: attempt.id, index: 0, level: 1)
    }
}

@Test func masteryUsesEarliestStableProblemAndExactHalfPointBoundaries() throws {
    let now = DomainFixtures.clock
    var state = LearningState(timeZoneID: "UTC")
    for run in 0..<3 {
        let first = run * 4
        let last = min(first + 4, 10)
        let started = now.addingTimeInterval(Double(run) * 100)
        var attempt = try DomainFixtures.attempt("run-\(run)",
            problems: (first..<last).map { DomainFixtures.problem("q\($0)", topics: ["sums", "arithmetic"]) },
            time: started)
        for index in attempt.problems.indices {
            let absolute = first + index
            if absolute >= 5 { try attempt.submit("3", at: index, now: started) }
            if absolute < 10 { try attempt.submit("4", at: index, now: started) }
        }
        state.attempts.append(attempt)
    }
    let replayTime = now.addingTimeInterval(300)
    var replay = try DomainFixtures.attempt("repeat", problems: [DomainFixtures.problem("q9")], time: replayTime)
    try replay.submit("4", at: 0, now: replayTime)
    state.attempts.append(replay)
    let topics = [Topic(id: "arithmetic", label: "Arithmetic"),
                  Topic(id: "sums", label: "Sums", parentID: "arithmetic")]
    let assessment = state.mastery(profileID: DomainFixtures.profile.id, topic: "arithmetic",
                                   at: replayTime.addingTimeInterval(1), topics: topics)
    #expect(assessment.problemCount == 10)
    #expect(assessment.testCount == 3)
    #expect(assessment.halfPoints == 15)
    #expect(assessment.level == .proficient)
    let expired = state.mastery(profileID: DomainFixtures.profile.id, topic: "arithmetic",
                                at: now.addingTimeInterval(92 * 86_400), topics: topics)
    #expect(expired.problemCount == 0)
    #expect(expired.level == .notYetAssessed)
}

@Test func finalizedMasterySnapshotAndSettingsSurviveCodingWithoutRewritingHistory() throws {
    let profile = DomainFixtures.profile
    let date = DomainFixtures.clock
    let taxonomy = [Topic(id: "arithmetic", label: "Arithmetic"),
                    Topic(id: "sums", label: "Sums", parentID: "arithmetic")]
    let problem = DomainFixtures.problem("math", topics: ["sums"])
    let test = DomainFixtures.test("single", problems: [problem])
    var state = LearningState(timeZoneID: "UTC")
    try state.saveProfile(profile, role: .parent)
    try state.saveSettings(TestSettings(questionCount: 1), profileID: profile.id, role: .parent)
    let id = try state.start(profileID: profile.id, requestID: UUID(), tests: [test],
                             problems: [problem], now: date, topics: taxonomy)
    try state.withAttempt(id, profileID: profile.id) { try $0.submit("4", at: 0, now: date) }
    let archived = state.recordedMastery?.first(where: { $0.assessment.topic == "arithmetic" })
    #expect(archived?.assessment.halfPoints == 2)
    #expect(archived?.assessment.testCount == 1)
    #expect(archived?.attemptID == id)
    try state.saveSettings(TestSettings(questionCount: 3), profileID: profile.id, role: .parent)
    _ = try state.practice("4", profileID: profile.id, attemptID: id, index: 0, now: date)
    try state.withAttempt(id, profileID: profile.id) { try $0.finish(now: date) }
    let restored = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(state))
    try restored.validate()
    #expect(restored.recordedMastery == state.recordedMastery)
    let history = restored.masteryHistory(profileID: profile.id, topic: "arithmetic",
                                          through: date.addingTimeInterval(92 * 86_400), topics: Topic.mathematics)
    #expect(history.first == archived?.assessment)
    #expect(history.last?.problemCount == 0)
    #expect(restored.attempts.first?.settings.questionCount == 1)
    #expect(restored.settings(for: profile.id).questionCount == 3)
}

@Test(arguments: [11, 12, 14, 15, 17, 18])
func masteryThresholdsUseExactHalfPoints(_ points: Int) throws {
    let now = DomainFixtures.clock
    let expected: [Int: MasteryLevel] = [
        11: .needsPractice, 12: .developing, 14: .developing, 15: .proficient, 17: .proficient, 18: .mastered
    ]
    var state = LearningState(timeZoneID: "UTC")
    for run in 0..<3 {
        let start = run * 4
        let end = min(start + 4, 10)
        let stamp = now.addingTimeInterval(Double(run) * 10)
        let problems = (start..<end).map { DomainFixtures.problem("threshold-\($0)") }
        var attempt = try DomainFixtures.attempt("test-\(run)", problems: problems, time: stamp)
        for index in attempt.problems.indices {
            let contribution = min(2, max(0, points - 2 * (start + index)))
            if contribution != 2 { try attempt.submit("3", at: index, now: stamp) }
            if contribution > 0 { try attempt.submit("4", at: index, now: stamp) }
        }
        try attempt.finish(now: stamp)
        state.attempts.append(attempt)
    }
    let assessment = state.mastery(profileID: DomainFixtures.profile.id, topic: "arithmetic",
                                   at: now.addingTimeInterval(50))
    #expect(assessment.halfPoints == points)
    #expect(assessment.level == expected[points])
}

@Test func analyticsUseDifferentAttemptedAssignedAndStartedDenominators() throws {
    let now = DomainFixtures.clock
    let problems = [DomainFixtures.problem("one"), DomainFixtures.problem("two")]
    var finished = try DomainFixtures.attempt(problems: problems)
    try finished.submit("3", at: 0, now: now)
    try finished.submit("4", at: 0, now: now.addingTimeInterval(10))
    try finished.finish(now: now.addingTimeInterval(30))
    var interrupted = try DomainFixtures.attempt("another", problems: problems,
        settings: TestSettings(questionCount: 2, allowResume: false), time: now.addingTimeInterval(40))
    try interrupted.pause(now: now.addingTimeInterval(41))
    interrupted.recover(now: now.addingTimeInterval(80), interrupted: true)
    var state = LearningState(timeZoneID: "UTC")
    state.attempts = [finished, interrupted]
    let metrics = state.metrics(profileID: DomainFixtures.profile.id,
                                interval: DateInterval(start: now, duration: 100), grade: 5)
    #expect(metrics.accuracy == 1)
    #expect(metrics.testScore == 0.5)
    #expect(metrics.firstAttemptAccuracy == 0)
    #expect(metrics.completionRate == 0.5)
    #expect(metrics.averageSubmissions == 2)
    #expect(metrics.activeSeconds == 30)
    let empty = state.metrics(profileID: DomainFixtures.profile.id, grade: 8)
    #expect(empty.accuracy == nil)
    #expect(empty.completionRate == nil)
}
