import Foundation
import Testing
@testable import OlympiadCore

@Test(arguments: Array(3...8))
func gradeEligibilityUsesEveryProblemRevision(grade: Int) throws {
    let profile = StudentProfile(name: "Sydney", grade: grade)
    let problems = (1...25).map { DomainFixtures.problem("g\(grade)-p\($0)", grade: grade) }
    let wrongGrade = grade == 8 ? 7 : grade + 1
    let ineligible = DomainFixtures.problem("ineligible", grade: wrongGrade)
    let invalid = DomainFixtures.test("A-wrong", problems: [ineligible] + problems.dropLast(), grade: grade)
    let valid = DomainFixtures.test("B-good", problems: problems, grade: grade)
    var state = LearningState(timeZoneID: "UTC")
    try state.saveProfile(profile, role: .parent)
    let id = try state.start(profileID: profile.id, requestID: UUID(), tests: [invalid, valid],
                             problems: problems + [ineligible], now: DomainFixtures.clock)
    #expect(state.attempts.first?.id == id)
    #expect(state.attempts.first?.test == valid)
    #expect(state.attempts.first?.problems.count == 25)
}

@Test func idempotentQuotaConsumeAndFolderRotationRetainsCursor() throws {
    let profile = DomainFixtures.profile
    let now = DomainFixtures.clock
    let problem = DomainFixtures.problem("shared")
    let a = DomainFixtures.test("a", folder: "a", problems: [problem])
    let c = DomainFixtures.test("c", folder: "c", problems: [problem])
    var state = LearningState(timeZoneID: "UTC")
    try state.saveProfile(profile, role: .parent)
    try state.saveSettings(TestSettings(dailyLimit: 2, questionCount: 1), profileID: profile.id, role: .parent)
    let requestID = UUID()
    let first = try state.start(profileID: profile.id, requestID: requestID, tests: [c, a], problems: [problem], now: now)
    #expect(try state.start(profileID: profile.id, requestID: requestID, tests: [], problems: [], now: now) == first)
    #expect(throws: LearningError.attemptInProgress) {
        try state.start(profileID: profile.id, requestID: UUID(), tests: [c], problems: [problem], now: now)
    }
    try state.withAttempt(first, profileID: profile.id) { try $0.finish(now: now) }
    state = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(state))
    let second = try state.start(profileID: profile.id, requestID: UUID(), tests: [c, a], problems: [problem], now: now)
    #expect(state.attempts.last?.test == c)
    try state.withAttempt(second, profileID: profile.id) { try $0.finish(now: now) }
    #expect(throws: LearningError.quotaReached) {
        try state.start(profileID: profile.id, requestID: UUID(), tests: [c, a], problems: [problem], now: now)
    }
}

@Test func movingZoneBackCannotReuseQuotaDate() throws {
    let profile = DomainFixtures.profile
    let midnight = Date(timeIntervalSince1970: 1_767_225_600)
    let start = midnight.addingTimeInterval(82_800)
    let problem = DomainFixtures.problem("p")
    let test = DomainFixtures.test("t", problems: [problem])
    var state = LearningState(timeZoneID: "UTC")
    try state.saveProfile(profile, role: .parent)
    try state.saveSettings(TestSettings(dailyLimit: 3, questionCount: 1, allowRepeats: true),
                           profileID: profile.id, role: .parent)
    let first = try state.start(profileID: profile.id, requestID: UUID(), tests: [test], problems: [problem], now: start)
    try state.withAttempt(first, profileID: profile.id) { try $0.finish(now: start) }
    try state.scheduleTimeZone("America/Los_Angeles", now: start, role: .parent)
    let restart = midnight.addingTimeInterval(86_401)
    state.recover(now: restart)
    #expect(state.timeZoneID == "America/Los_Angeles")
    #expect(throws: LearningError.quotaReached) {
        try state.start(profileID: profile.id, requestID: UUID(), tests: [test], problems: [problem], now: restart)
    }
    let nextDay = midnight.addingTimeInterval(120_000)
    _ = try state.start(profileID: profile.id, requestID: UUID(), tests: [test], problems: [problem], now: nextDay)
    #expect(state.attempts.count == 2)
}

@Test func sameNameIsolationAndValidSettingsSurviveCodingRoundTrip() throws {
    let a = DomainFixtures.profile
    var b = StudentProfile(name: a.name)
    var state = LearningState(timeZoneID: "UTC")
    try state.saveProfile(a, role: .parent)
    try state.saveProfile(b, role: .student(b.id))
    #expect(a.disambiguator != b.disambiguator)
    b.grade = 6
    #expect(throws: LearningError.unauthorized) { try state.saveProfile(b, role: .student(b.id)) }
    try state.saveProfile(b, role: .parent)
    #expect(throws: LearningError.unauthorized) {
        try state.saveSettings(TestSettings(questionCount: 4), profileID: a.id, role: .student(b.id))
    }
    try state.saveSettings(TestSettings(questionCount: 4), profileID: a.id, role: .parent)
    let restored = try JSONDecoder().decode(LearningState.self, from: JSONEncoder().encode(state))
    #expect(restored.settings(for: a.id).questionCount == 4)
    #expect(restored.profiles.last == b)
}

@Test func closedUngradedAttemptReleasesProfileButStillConsumesAStart() throws {
    let profile = DomainFixtures.profile
    let firstProblem = DomainFixtures.problem("p-one")
    let secondProblem = DomainFixtures.problem("p-two")
    let tests = [DomainFixtures.test("one", folder: "a", problems: [firstProblem]),
                 DomainFixtures.test("two", folder: "b", problems: [secondProblem])]
    let now = DomainFixtures.clock
    var state = LearningState(timeZoneID: "UTC")
    try state.saveProfile(profile, role: .parent)
    try state.saveSettings(TestSettings(dailyLimit: 2, questionCount: 1, allowResume: false),
                           profileID: profile.id, role: .parent)
    let first = try state.start(profileID: profile.id, requestID: UUID(), tests: tests,
                                problems: [firstProblem, secondProblem], now: now)
    try state.withAttempt(first, profileID: profile.id) { attempt in
        try attempt.submit("3", at: 0, now: now)
        try attempt.pause(now: now)
    }
    state.recover(now: now.addingTimeInterval(10), interrupted: true)
    #expect(state.attempts.first?.phase == .closedUngraded)
    #expect(state.attempts.first?.answeredCount == 1)
    _ = try state.start(profileID: profile.id, requestID: UUID(), tests: tests,
                        problems: [firstProblem, secondProblem], now: now.addingTimeInterval(11))
    #expect(state.attempts.last?.test.id == "two")
    let metrics = state.metrics(profileID: profile.id)
    #expect(metrics.started == 2)
    #expect(metrics.finalized == 0)
    #expect(metrics.completionRate == 0)
    #expect(metrics.accuracy == nil)
    #expect(throws: LearningError.invalidState) {
        try state.review(for: profile.id, attemptID: first, index: 0)
    }
    try state.validate()
}

@Test func restoreValidationRejectsAnOfficialAttemptWithoutAnOwningProfile() throws {
    var state = LearningState(timeZoneID: "UTC")
    state.attempts.append(try DomainFixtures.attempt(problems: [DomainFixtures.problem("orphaned")]))
    #expect(throws: LearningError.invalidState) { try state.validate() }
}
