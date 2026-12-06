import Foundation
import OlympiadCore

enum DomainFixtures {
    static let clock = Date(timeIntervalSince1970: 1_800_000_000)
    static let profile = StudentProfile(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!, name: "Taylor", grade: 5
    )

    static func problem(_ id: String, grade: Int = 5, multipleChoice: Bool = false,
                        topics: [String] = ["arithmetic"]) -> ProblemRevision {
        ProblemRevision(id: id, revision: 1, grades: [grade], statement: "What is 2 + 2?",
                        options: multipleChoice ? [Choice(id: "a", text: "4"), Choice(id: "b", text: "5")] : [],
                        rule: multipleChoice ? AnswerRule(kind: .singleChoice, correctChoiceID: "a") :
                            AnswerRule(kind: .numeric, accepted: ["4"]),
                        topics: topics, difficulty: 1, hints: ["Start at two.", "Count two more."],
                        solution: "Two more than two is four.", provenance: "Original synthetic test fixture")
    }

    static func test(_ id: String, folder: String = "a", problems: [ProblemRevision],
                     grade: Int = 5) -> TestRevision {
        TestRevision(id: id, revision: 1, folderID: folder, title: id,
                     grades: [grade], problems: problems.map(\.reference))
    }

    static func attempt(_ id: String = "set", problems: [ProblemRevision],
                        settings: TestSettings? = nil, time: Date = clock) throws -> OfficialAttempt {
        try OfficialAttempt(profileID: profile.id, test: test(id, problems: problems), problems: problems,
                            settings: settings ?? TestSettings(questionCount: problems.count),
                            grade: 5, startedAt: time)
    }
}
