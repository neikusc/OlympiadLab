import Foundation

/// Official selection reads only published revisions through this interface.
public protocol OfficialCatalogReading: Sendable {
    var approvedTests: [TestRevision] { get }
    var approvedProblems: [ProblemRevision] { get }
    var topics: [Topic] { get }
}

/// The result of a successful update is visible only after the whole mutation commits.
public protocol LearningTransactions<State>: Sendable {
    associatedtype State: Sendable

    func read() async throws -> State
    func update<Result: Sendable>(_ change: @Sendable (inout State) throws -> Result) async throws -> Result
}
