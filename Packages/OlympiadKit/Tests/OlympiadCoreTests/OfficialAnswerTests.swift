import Foundation
import Testing
@testable import OlympiadCore

@Test func exactNumericEquivalenceAndFormatBoundaries() throws {
    let rule = AnswerRule(kind: .numeric, accepted: ["-1/2"])
    #expect(try rule.grade("2 / -4"))
    #expect(try rule.grade("-.5"))
    #expect(try rule.grade("-0.50000000000"))
    #expect(try !rule.grade("-0.50000000001"))
    for invalid in ["-0.500000000000", "1/0", "1/2/3", "1e2", ".", "--1", "١٢", "3,4", "0/"] {
        #expect(throws: LearningError.invalidAnswer, "Rejected form: \(invalid)") {
            try rule.grade(invalid)
        }
    }
    #expect(try AnswerRule(kind: .numeric, accepted: ["999999999999"]).grade("999999999999"))
}

@Test func roundTiesAwayFromZeroAndToleranceIsInclusive() throws {
    let positives = AnswerRule(kind: .numeric, accepted: ["1.3"], precision: 1)
    let negatives = AnswerRule(kind: .numeric, accepted: ["-1.3"], precision: 1)
    #expect(try positives.grade("1.25"))
    #expect(try negatives.grade("-1.25"))
    #expect(try !negatives.grade("-1.24"))
    let tolerance = AnswerRule(kind: .numeric, accepted: ["1/2"], tolerance: "1/100")
    #expect(try tolerance.grade("0.49"))
    #expect(try tolerance.grade("0.51"))
    #expect(try !tolerance.grade("0.51000000001"))
    let extremes = AnswerRule(kind: .numeric, accepted: ["999999999999/999999999997"],
                              tolerance: "999999999999/999999999998")
    #expect(try !extremes.grade("-999999999999/999999999998"))
    #expect(throws: LearningError.invalidAnswer) {
        try AnswerRule(kind: .numeric, accepted: ["1"], tolerance: "-1").validate(choiceIDs: [])
    }
}

@Test func singleChoiceDraftDoesNotCountAndAcceptedChoiceLocks() throws {
    let first = DomainFixtures.problem("first", multipleChoice: true)
    let second = DomainFixtures.problem("second", multipleChoice: true)
    let now = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [first, second])
    try attempt.saveDraft("a", at: 0)
    try attempt.saveDraft("b", at: 0)
    #expect(attempt.answeredCount == 0)
    #expect(attempt.allowance(at: 0) == 1)
    #expect(throws: LearningError.invalidAnswer) { try attempt.submit("missing", at: 0, now: now) }
    #expect(attempt.allowance(at: 0) == 1)
    let request = UUID()
    let firstAnswer = try attempt.submit("b", at: 0, now: now, requestID: request)
    #expect(firstAnswer?.correct == false)
    #expect(try attempt.submit("a", at: 0, now: now, requestID: request) == firstAnswer)
    #expect(throws: LearningError.submissionLimit) { try attempt.submit("a", at: 0, now: now) }
    try attempt.saveDraft("a", at: 1)
    try attempt.finish(now: now)
    #expect(attempt.answeredCount == 1)
    #expect(attempt.result?.correctCount == 0)
    #expect(!attempt.questions[1].isAttempted)
}

@Test func malformedNumericInputPreservesAllowanceAndSolvesCountOnce() throws {
    let now = DomainFixtures.clock
    var attempt = try DomainFixtures.attempt(problems: [DomainFixtures.problem("one"), DomainFixtures.problem("two")])
    #expect(throws: LearningError.invalidAnswer) {
        try attempt.submit("broken", at: 0, now: now)
    }
    #expect(attempt.allowance(at: 0) == 3)
    #expect(try attempt.submit("3", at: 0, now: now)?.correct == false)
    #expect(try attempt.submit("8/2", at: 0, now: now)?.correct == true)
    #expect(attempt.allowance(at: 0) == 1)
    #expect(throws: LearningError.alreadySolved) { try attempt.submit("4", at: 0, now: now) }
    #expect(try attempt.submit("4.0", at: 1, now: now)?.correct == true)
    #expect(attempt.result?.cause == .allSolved)
    #expect(attempt.result?.correctCount == 2)
}
