import Foundation
import Testing
@testable import OlympiadCore

@Test func bundledContestSubmissionIsImmutableAndCanBeUngraded() throws {
    let start = Date(timeIntervalSince1970: 100)
    var contest = try ContestAttempt(profileID: UUID(), contestID: "beaver-test", title: "Synthetic contest",
                                     documentDigest: "revision", questionCount: 3, choices: ["A", "B", "C", "D"], startedAt: start)
    try contest.select("B", at: 0)
    try contest.select("A", at: 0)
    try contest.select("C", at: 2)
    try contest.select(nil, at: 2)
    #expect(throws: LearningError.invalidAnswer) { try contest.select("E", at: 1) }
    #expect(throws: LearningError.invalidState) { try contest.submit(key: ["A"], at: start) }
    var ungraded = contest
    try contest.submit(key: ["A", "B", "C"], at: start)
    try contest.submit(key: ["B", "C", "D"], at: start.addingTimeInterval(1))
    #expect(contest.correctCount == 1)
    #expect(contest.submittedAt == start)
    #expect(throws: LearningError.invalidState) { try contest.select("B", at: 1) }
    try ungraded.submit(key: nil, at: start)
    #expect(ungraded.correctCount == nil)
    #expect(ungraded.submittedAt == start)
    #expect(ungraded.answers == [0: "A"])
    let restored = try JSONDecoder().decode(ContestAttempt.self, from: JSONEncoder().encode(contest))
    try restored.validate()
    #expect(restored == contest)
}

@Test func allBlankContestReceivesZeroOutOfTheWholeTest() throws {
    let start = Date(timeIntervalSince1970: 100)
    var contest = try ContestAttempt(profileID: UUID(), contestID: "sample", title: "Sample contest",
                                     documentDigest: "revision", questionCount: 3, choices: ["A", "B"], startedAt: start)
    try contest.submit(key: ["A", "A", "B"], at: start)
    #expect(contest.correctCount == 0)
    #expect(contest.questionCount == 3)
    #expect(contest.answers.isEmpty)
}

@Test func writtenAnswersAreValidatedAndGradedBeforeFinalSubmission() throws {
    let now = Date(timeIntervalSince1970: 100)
    let rule = AnswerRule(kind: .numeric, accepted: ["1/2"])
    var contest = try ContestAttempt(profileID: UUID(), contestID: "mixed", title: "Mixed contest",
                                     documentDigest: "revision", questionCount: 3, choices: ["A", "B"],
                                     numericRules: [0: rule, 1: rule], startedAt: now)
    #expect(throws: LearningError.invalidAnswer) { try contest.submitNumeric("1/0", at: 0) }
    #expect(contest.submissions(at: 0).isEmpty)
    try contest.submitNumeric("1", at: 0)
    #expect(contest.submissions(at: 0).last?.correct == false)
    try contest.submitNumeric("2", at: 0)
    let data = try JSONEncoder().encode(contest)
    contest = try JSONDecoder().decode(ContestAttempt.self, from: data)
    try contest.submitNumeric("0.50", at: 0)
    #expect(contest.submissions(at: 0).map(\.correct) == [false, false, true])
    #expect(throws: LearningError.alreadySolved) { try contest.submitNumeric("1/2", at: 0) }
    for answer in ["0", "1", "2"] { try contest.submitNumeric(answer, at: 1) }
    #expect(throws: LearningError.submissionLimit) { try contest.submitNumeric("1/2", at: 1) }
    try contest.select("B", at: 2)
    #expect(contest.correctCount == nil)
    try contest.submit(key: ["", "", "B"], at: now)
    #expect(contest.correctCount == 2)
    #expect(contest.answeredCount == 3)
    try contest.validate()
}

@Test func writtenOnlyContestScoresAnUnansweredProblemAsZero() throws {
    let now = Date(timeIntervalSince1970: 100)
    let rule = AnswerRule(kind: .numeric, accepted: ["2"])
    var contest = try ContestAttempt(profileID: UUID(), contestID: "written", title: "Written contest",
                                     documentDigest: "revision", questionCount: 2, choices: [],
                                     numericRules: [0: rule, 1: rule], startedAt: now)
    try contest.submitNumeric("2", at: 0)
    try contest.submit(key: nil, at: now)
    #expect(contest.correctCount == 1)
    #expect(contest.questionCount == 2)
    #expect(contest.answeredCount == 1)
}
