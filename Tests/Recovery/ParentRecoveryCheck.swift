// swiftc App/OlympiadLab/LocalCredentials.swift Tests/Recovery/ParentRecoveryCheck.swift -o /tmp/check-recovery && /tmp/check-recovery
import Foundation

@main
struct ParentRecoveryCheck {
    @MainActor static func main() async throws {
        let store = LocalCredentials(service: "recovery-check", ephemeral: true)
        let password = "Temporary passphrase"
        func expectFailure(_ input: String, _ expected: AppAccessError) async throws {
            do {
                _ = try await store.recoverParent(code: input, newPassword: password)
                fatalError("Unexpected recovery success")
            } catch let error as AppAccessError {
                precondition(error == expected)
            }
        }

        let unrelated = UUID().uuidString + "-" + UUID().uuidString
        try await expectFailure(unrelated, .missingRecoveryCode)
        let original = try store.issueRecoveryCode()
        try await expectFailure(String(original.dropLast()), .malformedRecoveryCode)
        try await expectFailure(unrelated, .incorrectRecoveryCode)
        let changed = original.lowercased().replacingOccurrences(of: "-", with: "‑\n")
        let next = try await store.recoverParent(code: changed, newPassword: password)
        try store.verify(password, for: LocalCredentials.parent)
        try await expectFailure(original, .incorrectRecoveryCode)
        _ = try await store.recoverParent(code: next, newPassword: password)
        for _ in 0..<5 { try await expectFailure(unrelated, .incorrectRecoveryCode) }
        let deadline = try store.recoveryRetryDate()
        guard let deadline else { fatalError("Expected recovery cooldown") }
        precondition((30...32).contains(deadline.timeIntervalSinceNow))
        try await expectFailure(unrelated, .locked)
        let unchanged = try store.recoveryRetryDate()
        precondition(unchanged == deadline)
        print("Parent recovery checks passed")
    }
}
