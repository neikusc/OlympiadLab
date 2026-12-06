import Foundation
import Testing
@testable import OlympiadCore

@Test func activeSleepOrRelaunchDoesNotSuspendDeadline() throws {
    let start = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("first")])
    let deadline = attempt.deadline
    attempt.recover(now: start.addingTimeInterval(120), interrupted: true)
    #expect(attempt.deadline == deadline)
    #expect(attempt.remaining(at: start.addingTimeInterval(120)) == 2_580)
    attempt.recover(now: deadline, interrupted: true)
    let result = attempt.result
    #expect(result?.cause == .expired)
    attempt.recover(now: start, interrupted: true)
    #expect(attempt.result == result)
    #expect(try attempt.submit("4", at: 0, now: start) == nil)
}

@Test func persistedPauseRemainsFrozenAcrossOvernightRelaunch() throws {
    let start = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("first")])
    try attempt.pause(now: start.addingTimeInterval(60))
    let tomorrow = start.addingTimeInterval(86_400)
    let data = try JSONEncoder().encode(attempt)
    attempt = try JSONDecoder().decode(OfficialAttempt.self, from: data)
    attempt.recover(now: tomorrow, interrupted: true)
    #expect(attempt.phase == .paused)
    #expect(attempt.remaining(at: tomorrow) == 2_640)
    try attempt.resume(now: tomorrow)
    #expect(attempt.deadline == tomorrow.addingTimeInterval(2_640))
}

@Test func interruptedPausedAttemptClosesWithoutGradingAndRetainsHistory() throws {
    let start = DomainFixtures.clock
    let problems = [DomainFixtures.problem("first"), DomainFixtures.problem("second")]
    var attempt = try DomainFixtures.attempt(problems: problems,
        settings: TestSettings(questionCount: 2, allowPause: true, allowResume: false))
    try attempt.submit("4", at: 0, now: start)
    try attempt.pause(now: start.addingTimeInterval(60))
    attempt.recover(now: start.addingTimeInterval(86_400), interrupted: true)
    #expect(attempt.phase == .closedUngraded)
    #expect(attempt.result == nil)
    #expect(attempt.questions[0].submissions.count == 1)
    attempt.recover(now: start.addingTimeInterval(172_800), interrupted: true)
    #expect(attempt.events.count(where: { $0.kind == .closed }) == 1)
}

@Test(arguments: [30, 45, 60])
func rollbackCapsRemainingAtLesserOfBaselineAndFortyFiveMinutes(duration: Int) throws {
    let start = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("first")],
                                             settings: TestSettings(questionCount: 1, durationMinutes: duration))
    let rolledBack = start.addingTimeInterval(-600)
    attempt.recover(now: rolledBack, interrupted: true)
    #expect(attempt.remaining(at: rolledBack) == Double(min(45, duration) * 60))
    #expect(attempt.events.last?.kind == .clockAdjusted)
    attempt.recover(now: rolledBack, interrupted: true)
    #expect(attempt.events.count == 1)
}

@Test func submissionAtExpiryNeverCountsAndRetryDoesNotChangeResult() throws {
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("first")])
    let deadline = attempt.deadline
    #expect(try attempt.submit("4", at: 0, now: deadline) == nil)
    #expect(attempt.result?.correctCount == 0)
    #expect(attempt.result?.gradedAt == deadline)
    #expect(attempt.answeredCount == 0)
}

@Test func modestRollbackCanIncreaseRemainingWithoutChangingAnswers() throws {
    let start = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("first")])
    try attempt.submit("3", at: 0, now: start.addingTimeInterval(300))
    let recovered = start.addingTimeInterval(180)
    attempt.recover(now: recovered, interrupted: true)
    #expect(attempt.remaining(at: recovered) == 2_520)
    #expect(attempt.allowance(at: 0) == 2)
    #expect(attempt.events.count(where: { $0.kind == .clockAdjusted }) == 1)
}
