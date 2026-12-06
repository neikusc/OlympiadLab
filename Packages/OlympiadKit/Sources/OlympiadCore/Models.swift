import Foundation

public enum LearningError: Error, Equatable, LocalizedError, Sendable {
    case unauthorized, invalidName, invalidGrade, invalidSettings, invalidAnswer
    case unavailable, quotaReached, attemptInProgress, notFound, invalidState
    case invalidQuestion, submissionLimit, alreadySolved, expired, hintsUnavailable

    public var errorDescription: String? {
        switch self {
        case .unauthorized: "This action requires an authorized profile or role."
        case .invalidName: "Enter a name between 1 and 80 characters."
        case .invalidGrade: "Choose a grade from 3 through 8."
        case .invalidSettings: "Check that the settings contain positive, supported values."
        case .invalidAnswer: "Enter a valid answer. Numeric values support up to 12 digits per component."
        case .unavailable: "There is no approved test for this grade and question count."
        case .quotaReached: "All official starts for this day have been used."
        case .attemptInProgress: "Finish or recover the current official test first."
        case .notFound: "That record is unavailable."
        case .invalidState: "This action is unavailable in the current test state."
        case .invalidQuestion: "That question is unavailable."
        case .submissionLimit: "You have used the submissions for this problem."
        case .alreadySolved: "You solved this problem."
        case .expired: "Time has expired."
        case .hintsUnavailable: "Hints are unavailable for this review."
        }
    }
}

public enum LearningRole: Equatable, Sendable {
    case student(UUID), parent, developer

    public func permits(profileID: UUID) -> Bool {
        self == .parent || self == .student(profileID)
    }
}

public struct StudentProfile: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var grade: Int?

    public init(id: UUID = UUID(), name: String, grade: Int? = nil) {
        self.id = id
        self.name = name
        self.grade = grade
    }

    public func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.count <= 80 else { throw LearningError.invalidName }
        if let grade, !(3...8).contains(grade) { throw LearningError.invalidGrade }
    }

    public var disambiguator: String { String(id.uuidString.prefix(6)).uppercased() }
}

public struct TestSettings: Codable, Equatable, Sendable {
    public var dailyLimit: Int
    public var questionCount: Int
    public var durationMinutes: Int
    public var numericLimit: Int
    public var allowRepeats: Bool
    public var allowPause: Bool
    public var allowResume: Bool
    public var copper: Int
    public var silver: Int
    public var gold: Int
    public var hintLevels: Int
    public var reviewHints: Bool
    public var parentSolutions: Bool
    public var draftAutosaveSeconds: Double

    public init(
        dailyLimit: Int = 1, questionCount: Int = 25, durationMinutes: Int = 45,
        numericLimit: Int = 3, allowRepeats: Bool = false, allowPause: Bool = true,
        allowResume: Bool = true, copper: Int = 5, silver: Int = 10, gold: Int = 20,
        hintLevels: Int = 3, reviewHints: Bool = true, parentSolutions: Bool = true,
        draftAutosaveSeconds: Double = 1
    ) {
        self.dailyLimit = dailyLimit
        self.questionCount = questionCount
        self.durationMinutes = durationMinutes
        self.numericLimit = numericLimit
        self.allowRepeats = allowRepeats
        self.allowPause = allowPause
        self.allowResume = allowResume
        self.copper = copper
        self.silver = silver
        self.gold = gold
        self.hintLevels = hintLevels
        self.reviewHints = reviewHints
        self.parentSolutions = parentSolutions
        self.draftAutosaveSeconds = draftAutosaveSeconds
    }

    public func validate() throws {
        guard [dailyLimit, questionCount, durationMinutes, numericLimit, copper, silver, gold].allSatisfy({ $0 > 0 }),
              hintLevels >= 0, draftAutosaveSeconds > 0, draftAutosaveSeconds <= 2 else {
            throw LearningError.invalidSettings
        }
    }
}

public struct ContentRef: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let revision: Int

    public init(id: String, revision: Int) {
        self.id = id
        self.revision = revision
    }
}

public struct AssetReference: Codable, Hashable, Sendable {
    public let path: String
    public let mediaType: String
    public let byteCount: Int
    public let sha256: String
    public let alt: String

    public init(path: String, mediaType: String, byteCount: Int, sha256: String, alt: String) {
        self.path = path
        self.mediaType = mediaType
        self.byteCount = byteCount
        self.sha256 = sha256
        self.alt = alt
    }
}

public enum ContentBlockKind: String, Codable, Hashable, Sendable {
    case text, math, table, figure, list
}

public struct ContentBlock: Codable, Hashable, Sendable {
    public let kind: ContentBlockKind
    public let text: String?
    public let rows: [[String]]?
    public let items: [String]?
    public let figure: AssetReference?
    public let accessibilityLabel: String?

    public init(kind: ContentBlockKind, text: String? = nil, rows: [[String]]? = nil, items: [String]? = nil,
                figure: AssetReference? = nil, accessibilityLabel: String? = nil) {
        self.kind = kind
        self.text = text
        self.rows = rows
        self.items = items
        self.figure = figure
        self.accessibilityLabel = accessibilityLabel
    }
}

public struct Choice: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let text: String
    public let figure: AssetReference?

    public init(id: String, text: String, figure: AssetReference? = nil) {
        self.id = id
        self.text = text
        self.figure = figure
    }
}

public struct ProblemRevision: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let revision: Int
    public let grades: [Int]
    public let statement: String
    public let options: [Choice]
    public let rule: AnswerRule
    public let topics: [String]
    public let difficulty: Int
    public let hints: [String]
    public let solution: String
    public let figures: [AssetReference]
    public let provenance: String
    public let blocks: [ContentBlock]?
    public let solutionBlocks: [ContentBlock]?

    public var reference: ContentRef { ContentRef(id: id, revision: revision) }

    public init(id: String, revision: Int, grades: [Int], statement: String,
                options: [Choice] = [], rule: AnswerRule, topics: [String],
                difficulty: Int, hints: [String], solution: String,
                figures: [AssetReference] = [], provenance: String,
                blocks: [ContentBlock] = [], solutionBlocks: [ContentBlock] = []) {
        self.id = id
        self.revision = revision
        self.grades = grades
        self.statement = statement
        self.options = options
        self.rule = rule
        self.topics = topics
        self.difficulty = difficulty
        self.hints = hints
        self.solution = solution
        self.figures = figures
        self.provenance = provenance
        self.blocks = blocks
        self.solutionBlocks = solutionBlocks
    }
}

public struct TestRevision: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let revision: Int
    public let folderID: String
    public let title: String
    public let grades: [Int]
    public let problems: [ContentRef]
    public let provenance: String?

    public var reference: ContentRef { ContentRef(id: id, revision: revision) }

    public init(id: String, revision: Int, folderID: String, title: String, grades: [Int],
                problems: [ContentRef], provenance: String? = nil) {
        self.id = id
        self.revision = revision
        self.folderID = folderID
        self.title = title
        self.grades = grades
        self.problems = problems
        self.provenance = provenance
    }
}

public struct Topic: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let parentID: String?

    public init(id: String, label: String, parentID: String? = nil) {
        self.id = id
        self.label = label
        self.parentID = parentID
    }

    public static let mathematics = [
        Self(id: "arithmetic", label: "Arithmetic"),
        Self(id: "number-theory", label: "Number Theory"),
        Self(id: "algebra", label: "Algebra"),
        Self(id: "geometry", label: "Geometry"),
        Self(id: "measurement", label: "Measurement"),
        Self(id: "fractions-decimals", label: "Fractions and Decimals"),
        Self(id: "ratios-proportions", label: "Ratios and Proportions"),
        Self(id: "counting-combinatorics", label: "Counting and Combinatorics"),
        Self(id: "probability", label: "Probability"),
        Self(id: "logical-reasoning", label: "Logical Reasoning"),
        Self(id: "patterns-sequences", label: "Patterns and Sequences"),
        Self(id: "word-problems", label: "Mathematical Word Problems")
    ]
}
