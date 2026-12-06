import Foundation

public struct ContestAttempt: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let profileID: UUID
    public let contestID: String
    public let title: String
    public let documentDigest: String
    public let questionCount: Int
    public let choices: [String]
    public let startedAt: Date
    public private(set) var answers: [Int: String] = [:]
    public private(set) var submittedAt: Date?
    public private(set) var correctCount: Int?

    public init(profileID: UUID, contestID: String, title: String, documentDigest: String,
                questionCount: Int, choices: [String], startedAt: Date) throws {
        guard (1...200).contains(questionCount), (2...12).contains(choices.count),
              Set(choices).count == choices.count, choices.allSatisfy({ !$0.isEmpty }) else {
            throw LearningError.invalidSettings
        }
        id = UUID()
        self.profileID = profileID
        self.contestID = contestID
        self.title = title
        self.documentDigest = documentDigest
        self.questionCount = questionCount
        self.choices = choices
        self.startedAt = startedAt
    }

    public mutating func select(_ answer: String?, at index: Int) throws {
        guard submittedAt == nil else { throw LearningError.invalidState }
        guard (0..<questionCount).contains(index) else { throw LearningError.invalidQuestion }
        if let answer, !choices.contains(answer) { throw LearningError.invalidAnswer }
        answers[index] = answer
    }

    public mutating func submit(key: [String]?, at date: Date) throws {
        guard submittedAt == nil else { return }
        if let key {
            guard key.count == questionCount, key.allSatisfy(choices.contains) else { throw LearningError.invalidState }
            correctCount = answers.count { index, answer in key[index] == answer }
        }
        submittedAt = max(startedAt, date)
    }

    public func validate() throws {
        guard (1...200).contains(questionCount), (2...12).contains(choices.count),
              Set(choices).count == choices.count, choices.allSatisfy({ !$0.isEmpty }),
              answers.allSatisfy({ (0..<questionCount).contains($0.key) && choices.contains($0.value) }),
              submittedAt.map({ $0 >= startedAt }) ?? (correctCount == nil),
              correctCount.map({ (0...answers.count).contains($0) }) ?? true else { throw LearningError.invalidState }
    }
}
