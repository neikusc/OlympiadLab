import AppKit
import CommonCrypto
import Foundation
import LocalAuthentication
import Security

enum AppAccessError: LocalizedError {
    case denied, locked, invalidPassword, unavailable, cancelled, missingGrade, cryptography

    case malformedRecoveryCode, missingRecoveryCode, incorrectRecoveryCode

    var errorDescription: String? {
        switch self {
        case .malformedRecoveryCode: "Check the recovery code format. Paste both parts of the 73-character code, including the hyphens."
        case .missingRecoveryCode: "No parent recovery code was found in this Mac account’s Keychain."
        case .incorrectRecoveryCode: "This recovery code doesn’t match the one saved for this Mac account. Check the latest code before trying again."
        case .denied: "This action needs permission from the appropriate account."
        case .locked: "Too many attempts. Wait a moment and try again."
        case .invalidPassword: "Use a passphrase of at least eight characters."
        case .unavailable: "This item is unavailable. Your saved records have been preserved."
        case .cancelled: "Authorization was cancelled."
        case .missingGrade: "Ask a parent to set your grade before starting a test."
        case .cryptography: "The system could not protect the passphrase."
        }
    }
}

@MainActor
final class LocalCredentials {
    private struct Credential: Codable {
        let salt: Data
        let verifier: Data
        var failed: Int = 0
        var until: Date?
        var passwordless: Bool?
    }

    private let service: String
    private let ephemeral: Bool
    private var ephemeralRecords: [String: Credential] = [:]
    static let parent = "parent"
    static let developer = "developer"
    private static let recovery = "parent-recovery"

    init(service: String, ephemeral: Bool = false) {
        self.service = service
        self.ephemeral = ephemeral
    }

    func exists(_ account: String) throws -> Bool {
        try read(account) != nil
    }

    func allowsPasswordlessAccess(for student: UUID) throws -> Bool {
        try read(student.uuidString)?.passwordless == true
    }

    func allowPasswordlessAccess(for student: UUID, createOnly: Bool = false) throws {
        let record = Credential(salt: Data(), verifier: Data(), passwordless: true)
        try write(record, for: student.uuidString, createOnly: createOnly)
    }

    func set(_ password: String, for account: String, createOnly: Bool = false) throws {
        guard password.count >= 8, password.utf8.count <= 1024 else { throw AppAccessError.invalidPassword }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw AppAccessError.cryptography
        }
        let salt = Data(bytes)
        let record = try Credential(salt: salt, verifier: Self.derive(password, salt: salt))
        try write(record, for: account, createOnly: createOnly)
    }

    func verify(_ password: String, for account: String) throws {
        guard password.utf8.count <= 1024, var record = try read(account), record.passwordless != true else {
            throw AppAccessError.denied
        }
        if let until = record.until, until > .now { throw AppAccessError.locked }
        let candidate = try Self.derive(password, salt: record.salt)
        var mismatch: UInt8 = 0
        for (actual, expected) in zip(candidate, record.verifier) { mismatch |= actual ^ expected }
        guard candidate.count == record.verifier.count, mismatch == 0 else {
            record.failed = min(record.failed + 1, 10)
            if record.failed >= 5 {
                record.until = .now.addingTimeInterval(Double(1 << record.failed))
            }
            try write(record, for: account)
            throw AppAccessError.denied
        }
        if record.failed != 0 || record.until != nil {
            record.failed = 0
            record.until = nil
            try write(record, for: account)
        }
    }

    func recoveryRetryDate() throws -> Date? {
        guard let until = try read(Self.recovery)?.until, until > .now else { return nil }
        return until
    }

    func issueRecoveryCode() throws -> String {
        let code = UUID().uuidString + "-" + UUID().uuidString
        try set(code, for: Self.recovery)
        return code
    }

    func recoverParent(code: String, newPassword: String) async throws -> String {
        // Canonicalize only the printed UUIDs. Passphrases remain case-sensitive.
        let input = code.filter { !$0.isWhitespace }
            .replacingOccurrences(of: "[‐‑‒–—−]", with: "-", options: .regularExpression)
        guard input.utf8.count == 73, input.count == 73, input.dropFirst(36).first == "-",
              let first = UUID(uuidString: String(input.prefix(36))),
              let second = UUID(uuidString: String(input.suffix(36))) else {
            throw AppAccessError.malformedRecoveryCode
        }
        do {
            try verify(first.uuidString + "-" + second.uuidString, for: Self.recovery)
        } catch AppAccessError.denied {
            guard try exists(Self.recovery) else { throw AppAccessError.missingRecoveryCode }
            throw AppAccessError.incorrectRecoveryCode
        }
        if !ephemeral {
            let context = LAContext()
            let allowed = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Recover OlympiadLab parent access using the parent recovery code."
            )
            guard allowed else { throw AppAccessError.cancelled }
        }
        try set(newPassword, for: Self.parent)
        return try issueRecoveryCode()
    }

    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }

    private func read(_ account: String) throws -> Credential? {
        if ephemeral { return ephemeralRecords[account] }
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw AppAccessError.unavailable }
        return try JSONDecoder().decode(Credential.self, from: data)
    }

    private func write(_ record: Credential, for account: String, createOnly: Bool = false) throws {
        if ephemeral {
            guard !createOnly || ephemeralRecords[account] == nil else { throw AppAccessError.denied }
            ephemeralRecords[account] = record
            return
        }
        let request = query(account)
        let attributes = [kSecValueData as String: try JSONEncoder().encode(record)]
        if createOnly {
            let status = SecItemAdd(request.merging(attributes) { first, _ in first } as CFDictionary, nil)
            if status == errSecDuplicateItem { throw AppAccessError.denied }
            guard status == errSecSuccess else { throw AppAccessError.unavailable }
            return
        }
        let status = SecItemUpdate(request as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let add = request.merging(attributes) { first, _ in first }
            guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw AppAccessError.unavailable }
        } else if status != errSecSuccess {
            throw AppAccessError.unavailable
        }
    }

    private static func derive(_ password: String, salt: Data) throws -> Data {
        let input = Array(password.utf8)
        var output = [UInt8](repeating: 0, count: 32)
        let length = output.count
        let status = input.withUnsafeBytes { pass in
            salt.withUnsafeBytes { saltBytes in
                output.withUnsafeMutableBytes { key in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2), pass.baseAddress?.assumingMemoryBound(to: CChar.self), input.count,
                        saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
                        key.baseAddress?.assumingMemoryBound(to: UInt8.self), length
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw AppAccessError.cryptography }
        return Data(output)
    }
}
