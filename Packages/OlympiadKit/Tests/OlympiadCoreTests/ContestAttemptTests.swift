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
