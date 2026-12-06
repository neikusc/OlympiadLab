import Foundation
import OlympiadCore

public struct CatalogManifest: Codable, Sendable {
    public let schemaVersion: Int
    public let folderID: String
    public let title: String
    public let subjectID: String
    public let tests: [TestRevision]
    public let problems: [ProblemRevision]
    public let topics: [Topic]

    public init(
        schemaVersion: Int, folderID: String, title: String, subjectID: String = "math",
        tests: [TestRevision], problems: [ProblemRevision], topics: [Topic]
    ) {
        self.schemaVersion = schemaVersion
        self.folderID = folderID
        self.title = title
        self.subjectID = subjectID
        self.tests = tests
        self.problems = problems
        self.topics = topics
    }
}

public enum CatalogItemKind: String, Codable, Sendable {
    case test, problem
}

public enum CatalogReviewState: String, Codable, Sendable {
    case draft, pendingReview, approved, rejected
}

public enum CatalogReviewDecision: String, Codable, Sendable {
    case approve, reject
}

public enum ContentReviewerRole: String, Codable, Sendable {
    case parent, developer, student
}

public struct ContentReviewer: Codable, Sendable {
    public let id: String
    public let role: ContentReviewerRole

    public init(id: String, role: ContentReviewerRole) {
        self.id = id
        self.role = role
    }

    fileprivate var mayReview: Bool {
        role != .student && !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct ContentReview: Codable, Sendable, Identifiable {
    public let revision: ContentRef
    public let kind: CatalogItemKind
    public private(set) var state: CatalogReviewState
    public private(set) var reviewer: ContentReviewer?
    public private(set) var reviewedAt: Date?

    public var id: String { "\(kind.rawValue):\(revision.id):\(revision.revision)" }

    init(revision: ContentRef, kind: CatalogItemKind) {
        self.revision = revision
        self.kind = kind
        self.state = .pendingReview
    }

    mutating func resolve(_ decision: CatalogReviewDecision, by reviewer: ContentReviewer, at: Date) {
        state = decision == .approve ? .approved : .rejected
        self.reviewer = reviewer
        reviewedAt = at
    }
}

public struct CatalogLibrary: Codable, OfficialCatalogReading {
    public private(set) var tests: [TestRevision] = []
    public private(set) var problems: [ProblemRevision] = []
    public private(set) var topics: [Topic] = []
    public private(set) var reviews: [ContentReview] = []

    public init() {}

    public var approvedProblems: [ProblemRevision] {
        let approved = approvedReferences(.problem)
        return problems.filter { approved.contains(ContentRef(id: $0.id, revision: $0.revision)) }
    }

    public var approvedTests: [TestRevision] {
        let approvedTestReferences = approvedReferences(.test)
        let approvedProblemReferences = approvedReferences(.problem)
        let eligible = tests.filter { test in
            approvedTestReferences.contains(ContentRef(id: test.id, revision: test.revision))
                && test.problems.allSatisfy { approvedProblemReferences.contains($0) }
        }
        return Dictionary(grouping: eligible, by: \.id).values
            .compactMap { candidates in candidates.max { $0.revision < $1.revision } }
            .sorted { ($0.folderID, $0.id) < ($1.folderID, $1.id) }
    }

    public var pendingReviews: [ContentReview] {
        reviews.filter { $0.state == .pendingReview }
    }

    /// Checks a decoded catalog before the restored store can be activated.
    public func validate() throws {
        guard tests.isEmpty == problems.isEmpty else {
            throw ContentError.invalid("The stored catalog must contain both tests and problem revisions.")
        }
        try ContentImporter.validateContent(tests: tests, problems: problems, topics: topics)

        var testRevisions = Set(tests.map(\.reference))
        var problemRevisions = Set(problems.map(\.reference))
        for review in reviews {
            let match: ContentRef?
            switch review.kind {
            case .test: match = testRevisions.remove(review.revision)
            case .problem: match = problemRevisions.remove(review.revision)
            }
            guard match != nil else {
                throw ContentError.invalid("The stored review for \(review.id) is duplicate or has no matching revision.")
            }
            switch review.state {
            case .draft, .pendingReview:
                guard review.reviewer == nil, review.reviewedAt == nil else {
                    throw ContentError.invalid("The review for \(review.id) has audit details before a decision.")
                }
            case .approved, .rejected:
                guard review.reviewer?.mayReview == true,
                      review.reviewedAt?.timeIntervalSinceReferenceDate.isFinite == true else {
                    throw ContentError.invalid("The review decision for \(review.id) lacks an authorized reviewer or review date.")
                }
            }
        }
        guard testRevisions.isEmpty && problemRevisions.isEmpty else {
            throw ContentError.invalid("The stored catalog is missing review states for one or more revisions.")
        }
    }

    public mutating func stage(_ catalog: ValidatedCatalog) throws {
        try stage(catalog.manifest)
    }

    mutating func stage(_ manifest: CatalogManifest) throws {
        try ContentImporter.validateManifest(manifest)
        var staged = self
        for topic in manifest.topics {
            if let existing = staged.topics.first(where: { $0.id == topic.id }) {
                guard existing == topic else {
                    throw ContentError.conflict("topic \(topic.id)")
                }
            } else {
                staged.topics.append(topic)
            }
        }
        for problem in manifest.problems {
            let ref = ContentRef(id: problem.id, revision: problem.revision)
            if let existing = staged.problems.first(where: { $0.id == ref.id && $0.revision == ref.revision }) {
                guard existing == problem else { throw ContentError.conflict("problem \(ref.id) revision \(ref.revision)") }
            } else {
                staged.problems.append(problem)
                staged.reviews.append(ContentReview(revision: ref, kind: .problem))
            }
        }
        for test in manifest.tests {
            let ref = ContentRef(id: test.id, revision: test.revision)
            if let existing = staged.tests.first(where: { $0.id == ref.id && $0.revision == ref.revision }) {
                guard existing == test else { throw ContentError.conflict("test \(ref.id) revision \(ref.revision)") }
            } else {
                staged.tests.append(test)
                staged.reviews.append(ContentReview(revision: ref, kind: .test))
            }
        }
        self = staged
    }

    public mutating func review(
        _ revision: ContentRef, kind: CatalogItemKind, decision: CatalogReviewDecision,
        reviewer: ContentReviewer, at date: Date = .now
    ) throws {
        guard reviewer.mayReview else {
            throw ContentError.unauthorizedReview
        }
        guard date.timeIntervalSinceReferenceDate.isFinite else {
            throw ContentError.invalid("The review date must be valid.")
        }
        guard let index = reviews.firstIndex(where: { $0.kind == kind && $0.revision == revision }) else {
            throw ContentError.invalid("There is no staged \(kind.rawValue) \(revision.id) revision \(revision.revision).")
        }
        let existing = reviews[index]
        let targetState: CatalogReviewState = decision == .approve ? .approved : .rejected
        if existing.state == targetState { return }
        guard existing.state == .pendingReview else {
            throw ContentError.invalid("A reviewed revision is immutable. Import a new revision to review a change.")
        }
        reviews[index].resolve(decision, by: reviewer, at: date)
    }

    private func approvedReferences(_ kind: CatalogItemKind) -> Set<ContentRef> {
        Set(reviews.lazy.filter { $0.kind == kind && $0.state == .approved }.map(\.revision))
    }
}
