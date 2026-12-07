import Foundation

public struct ContestAttempt: Codable, Equatable, Identifiable, Sendable {
    public struct NumericSubmission: Codable, Equatable, Sendable {
        public let answer: String
        public let correct: Bool
    }

    public static let numericSubmissionLimit = 3

    public let id: UUID
    public let profileID: UUID
    public let contestID: String
    public let title: String
    public let documentDigest: String
    public let questionCount: Int
    public let choices: [String]
    public let startedAt: Date
    private let numericRules: [Int: AnswerRule]?
    public private(set) var answers: [Int: String] = [:]
    private var numericSubmissions: [Int: [NumericSubmission]]?
    public private(set) var submittedAt: Date?
    public private(set) var correctCount: Int?

    public init(profileID: UUID, contestID: String, title: String, documentDigest: String,
                questionCount: Int, choices: [String], numericRules: [Int: AnswerRule] = [:], startedAt: Date) throws {
        try Self.validateQuestions(questionCount, choices: choices, numericRules: numericRules)
        id = UUID()
        self.profileID = profileID
        self.contestID = contestID
        self.title = title
        self.documentDigest = documentDigest
        self.questionCount = questionCount
        self.choices = choices
        self.numericRules = numericRules.isEmpty ? nil : numericRules
        self.startedAt = startedAt
    }

    public var answeredCount: Int { answers.count + (numericSubmissions?.count ?? 0) }

    public func submissions(at index: Int) -> [NumericSubmission] { numericSubmissions?[index] ?? [] }

    public func numericRule(at index: Int) -> AnswerRule? { numericRules?[index] }

    public mutating func submitNumeric(_ answer: String, at index: Int) throws {
        guard submittedAt == nil else { throw LearningError.invalidState }
        guard let rule = numericRule(at: index) else { throw LearningError.invalidQuestion }
        var previous = submissions(at: index)
        guard previous.last?.correct != true else { throw LearningError.alreadySolved }
        guard previous.count < Self.numericSubmissionLimit else { throw LearningError.submissionLimit }
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        previous.append(try NumericSubmission(answer: trimmed, correct: rule.grade(trimmed)))
        var submissionsByQuestion = numericSubmissions ?? [:]
        submissionsByQuestion[index] = previous
        numericSubmissions = submissionsByQuestion
    }

    public mutating func select(_ answer: String?, at index: Int) throws {
        guard submittedAt == nil else { throw LearningError.invalidState }
        guard (0..<questionCount).contains(index), numericRule(at: index) == nil else { throw LearningError.invalidQuestion }
        if let answer, !choices.contains(answer) { throw LearningError.invalidAnswer }
        answers[index] = answer
    }

    public mutating func submit(key: [String]?, at date: Date) throws {
        guard submittedAt == nil else { return }
        let solved = (numericSubmissions ?? [:]).values.count { $0.last?.correct == true }
        if let key {
            guard key.count == questionCount, key.enumerated().allSatisfy({ index, answer in
                numericRule(at: index) != nil ? answer.isEmpty : choices.contains(answer)
            }) else { throw LearningError.invalidState }
            correctCount = solved + answers.count { index, answer in key[index] == answer }
        } else if numericRules?.count == questionCount {
            correctCount = solved
        }
        submittedAt = max(startedAt, date)
    }

    public func validate() throws {
        try Self.validateQuestions(questionCount, choices: choices, numericRules: numericRules ?? [:])
        guard answers.allSatisfy({ (0..<questionCount).contains($0.key) && numericRule(at: $0.key) == nil && choices.contains($0.value) }),
              submittedAt.map({ $0 >= startedAt }) ?? (correctCount == nil),
              correctCount.map({ (0...answeredCount).contains($0) }) ?? true else { throw LearningError.invalidState }
        for (index, submissions) in numericSubmissions ?? [:] {
            guard let rule = numericRule(at: index), (1...Self.numericSubmissionLimit).contains(submissions.count),
                  !submissions.dropLast().contains(where: \.correct),
                  try submissions.allSatisfy({ try rule.grade($0.answer) == $0.correct }) else { throw LearningError.invalidState }
        }
    }

    private static func validateQuestions(_ count: Int, choices: [String], numericRules: [Int: AnswerRule]) throws {
        guard (1...200).contains(count), numericRules.keys.allSatisfy({ (0..<count).contains($0) }),
              numericRules.count == count ? choices.isEmpty : (2...12).contains(choices.count),
              Set(choices).count == choices.count, choices.allSatisfy({ !$0.isEmpty }) else { throw LearningError.invalidSettings }
        for rule in numericRules.values {
            guard rule.kind == .numeric else { throw LearningError.invalidAnswer }
            try rule.validate(choiceIDs: [])
        }
    }
}
