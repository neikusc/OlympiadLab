import Foundation
import OlympiadCore
import Testing
@testable import OlympiadContent

struct ContentImportTests {
    @Test func pendingAndRejectedKeysCannotGoOfficial() throws {
        var library = CatalogLibrary()
        let first = manifest(revision: 1, answer: "999")
        try library.stage(first)
        #expect(library.approvedTests.isEmpty)
        #expect(library.approvedProblems.isEmpty)
        let parent = ContentReviewer(id: "test-parent", role: .parent)
        try library.review(
            ContentRef(id: "arithmetic-1", revision: 1),
            kind: .problem, decision: .reject, reviewer: parent
        )
        let second = manifest(revision: 2, answer: "6")
        try library.stage(second)
        try library.review(
            ContentRef(id: "arithmetic", revision: 2),
            kind: .test, decision: .approve, reviewer: parent
        )
        #expect(library.approvedTests.isEmpty)
        try library.review(
            ContentRef(id: "arithmetic-1", revision: 2),
            kind: .problem, decision: .approve, reviewer: parent
        )
        #expect(library.approvedTests.map(\.revision) == [2])
        #expect(library.problems.map(\.revision).sorted() == [1, 2])
        #expect(library.reviews.contains { $0.state == .rejected })
    }

    @Test func studentCannotApproveAndConflictingRevisionIsAtomic() throws {
        var library = CatalogLibrary()
        try library.stage(manifest())
        try library.stage(manifest())
        #expect(library.tests.count == 1)
        let student = ContentReviewer(id: "student-1", role: .student)
        #expect(throws: ContentError.self) {
            try library.review(
                ContentRef(id: "arithmetic", revision: 1),
                kind: .test, decision: .approve, reviewer: student
            )
        }
        #expect(throws: ContentError.self) {
            try library.stage(manifest(answer: "23"))
        }
        #expect(library.tests.count == 1)
        #expect(library.approvedTests.isEmpty)
    }

    @Test func duplicateStableProblemAndIneligibleGradeAreRejected() throws {
        #expect(throws: ContentError.self) {
            try ContentImporter.validateManifest(manifest(repeatProblem: true))
        }
        #expect(throws: ContentError.self) {
            try ContentImporter.validateManifest(manifest(problemGrades: [6]))
        }
    }

    @Test func rejectsActiveMarkupAndAcceptsAnAccessibleFraction() {
        #expect(ContentImporter.isSupportedMathML("<math><mfrac><mn>1</mn><mn>2</mn></mfrac></math>"))
        #expect(!ContentImporter.isSupportedMathML("<math><script>alert(1)</script></math>"))
        #expect(!ContentImporter.isSupportedMathML("<math href=\"https://example.com\"><mn>1</mn></math>"))
        #expect(!ContentImporter.isSupportedMathML("<math><mfrac><mn>1</mn></mfrac></math>"))
    }

    @Test func folderValidationRejectsSymlink() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }

        let source = folder.appendingPathComponent("source.json")
        try JSONEncoder().encode(manifest()).write(to: source)
        let manifestURL = folder.appendingPathComponent("manifest.json")
        try fm.createSymbolicLink(at: manifestURL, withDestinationURL: source)
        #expect(throws: ContentError.self) {
            _ = try ContentImporter.validate(folder: folder)
        }
    }

    @Test func eachOriginalSampleDecodesWithCompleteGradeEligibleAssets() throws {
        for grade in 3...8 {
            let catalog = try ContentImporter.validate(folder: fixtures.appendingPathComponent("grade-\(grade)"))
            #expect(catalog.manifest.tests.count == 1)
            #expect(catalog.manifest.tests.first?.grades == [grade])
            #expect(catalog.manifest.problems.count == 25)
            let assets = try catalog.assetData()
            #expect(assets.count == 4)
            var library = CatalogLibrary()
            try library.stage(catalog)
            #expect(library.approvedTests.isEmpty)
        }
    }

    @Test func tamperedImageCannotEnterStaging() throws {
        let fm = FileManager.default
        let source = fixtures.appendingPathComponent("grade-3")
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.copyItem(at: source, to: folder)
        defer { try? fm.removeItem(at: folder) }

        let asset = folder.appendingPathComponent("assets/covered-grid.png")
        var bytes = try Data(contentsOf: asset)
        bytes[40] ^= 1
        try bytes.write(to: asset)
        #expect(throws: ContentError.self) {
            _ = try ContentImporter.validate(folder: folder)
        }
    }

    @Test func rejectingANewRevisionPreservesAlreadyApprovedTest() throws {
        var library = CatalogLibrary()
        let parent = ContentReviewer(id: "parent-1", role: .parent)
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        try library.stage(manifest())
        try library.review(
            ContentRef(id: "arithmetic-1", revision: 1),
            kind: .problem, decision: .approve, reviewer: parent, at: timestamp
        )
        try library.review(
            ContentRef(id: "arithmetic", revision: 1),
            kind: .test, decision: .approve, reviewer: parent, at: timestamp
        )
        try library.stage(manifest(revision: 2, answer: "999"))
        try library.review(
            ContentRef(id: "arithmetic-1", revision: 2),
            kind: .problem, decision: .reject, reviewer: parent, at: timestamp
        )
        let snapshot = try JSONEncoder().encode(library)
        let restored = try JSONDecoder().decode(CatalogLibrary.self, from: snapshot)
        #expect(restored.approvedTests.map(\.revision) == [1])
        #expect(restored.approvedProblems.map(\.revision) == [1])
        #expect(restored.reviews.allSatisfy { $0.state == .pendingReview || $0.reviewedAt == timestamp })
    }

    @Test func restoreRejectsInconsistentCatalogRevisionsAndReviewRecords() throws {
        var library = CatalogLibrary()
        try library.stage(manifest())
        try library.review(
            ContentRef(id: "arithmetic", revision: 1),
            kind: .test, decision: .approve, reviewer: ContentReviewer(id: "parent-1", role: .parent)
        )

        let bytes = try JSONEncoder().encode(library)
        let roundTripped = try JSONDecoder().decode(CatalogLibrary.self, from: bytes)
        try roundTripped.validate()
        #expect(roundTripped.approvedTests.isEmpty)

        func candidate(changing change: (inout [String: Any]) throws -> Void) throws -> CatalogLibrary {
            var snapshot = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            try change(&snapshot)
            let encoded = try JSONSerialization.data(withJSONObject: snapshot)
            return try JSONDecoder().decode(CatalogLibrary.self, from: encoded)
        }

        let duplicate = try candidate { snapshot in
            var reviews = try #require(snapshot["reviews"] as? [[String: Any]])
            reviews.append(try #require(reviews.first))
            snapshot["reviews"] = reviews
        }
        #expect(throws: ContentError.self) { try duplicate.validate() }

        let unauthorized = try candidate { snapshot in
            var reviews = try #require(snapshot["reviews"] as? [[String: Any]])
            let index = try #require(reviews.firstIndex { $0["state"] as? String == "approved" })
            reviews[index]["reviewer"] = ["id": "child-1", "role": "student"]
            snapshot["reviews"] = reviews
        }
        #expect(throws: ContentError.self) { try unauthorized.validate() }

        let dangling = try candidate { snapshot in
            var tests = try #require(snapshot["tests"] as? [[String: Any]])
            tests[0]["problems"] = [["id": "arithmetic-1", "revision": 2]]
            snapshot["tests"] = tests
        }
        #expect(throws: ContentError.self) { try dangling.validate() }

        let wrongGrade = try candidate { snapshot in
            var tests = try #require(snapshot["tests"] as? [[String: Any]])
            tests[0]["grades"] = [6]
            snapshot["tests"] = tests
        }
        #expect(throws: ContentError.self) { try wrongGrade.validate() }

        let cycle = try candidate { snapshot in
            var topics = try #require(snapshot["topics"] as? [[String: Any]])
            topics[0]["parentID"] = "arithmetic"
            snapshot["topics"] = topics
        }
        #expect(throws: ContentError.self) { try cycle.validate() }
    }

    private var fixtures: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tests/Fixtures/Content/SampleContent")
    }

    private func manifest(
        revision: Int = 1, answer: String = "6", problemGrades: [Int] = [5],
        repeatProblem: Bool = false
    ) -> CatalogManifest {
        let ref = ContentRef(id: "arithmetic-1", revision: revision)
        return CatalogManifest(
            schemaVersion: 1, folderID: "synthetic", title: "Original arithmetic",
            tests: [
                TestRevision(
                    id: "arithmetic", revision: revision, folderID: "synthetic",
                    title: "Place value", grades: [5], problems: repeatProblem ? [ref, ref] : [ref],
                    provenance: "Original synthetic OlympiadLab fixture"
                )
            ],
            problems: [
                ProblemRevision(
                    id: ref.id, revision: revision, grades: problemGrades,
                    statement: "What is 2 × 3?", rule: AnswerRule(kind: .numeric, accepted: [answer]),
                    topics: ["arithmetic"], difficulty: 1,
                    hints: ["Think of two groups of three."],
                    solution: "Three plus three is six.", provenance: "Original synthetic fixture"
                )
            ],
            topics: [Topic(id: "arithmetic", label: "Arithmetic")]
        )
    }
}
