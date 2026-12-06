import CommonCrypto
import CryptoKit
import Foundation
import Security

struct BackupManifest: Codable, Equatable {
    static let currentFormat = 1
    let formatVersion: Int
    let createdAt: Date
    let schemaVersion: Int
    let supportedSchemaRange: ClosedRange<Int>
    let fileSize: UInt64
    let sha256: String

    init(database: URL, schemaVersion: Int) throws {
        formatVersion = Self.currentFormat
        createdAt = Date()
        self.schemaVersion = schemaVersion
        supportedSchemaRange = StoreSchema.supported
        (fileSize, sha256) = try Self.digest(database)
    }

    func verify(_ database: URL) throws {
        guard formatVersion == Self.currentFormat,
              supportedSchemaRange.contains(schemaVersion),
              StoreSchema.supported.contains(schemaVersion) else { throw StoreError.invalidBackup }
        let (size, digest) = try Self.digest(database)
        guard size == fileSize, digest == sha256 else { throw StoreError.invalidBackup }
    }

    private static func digest(_ file: URL) throws -> (UInt64, String) {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var digest = SHA256()
        var size: UInt64 = 0
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            digest.update(data: chunk)
            size += UInt64(chunk.count)
        }
        return (size, digest.finalize().map { String(format: "%02x", Int($0)) }.joined())
    }
}

enum RecoveryPackage {
    static let manifestName = "manifest.json"

    private static let magic = Data("OLYBKP01".utf8)
    private static let saltSize = 16
    private static let chunkSize = 1_048_576
    private static let frameOverhead = 28   // 12-byte nonce and 16-byte GCM authentication tag.
    private static let iterations: UInt32 = 600_000

    static func writeManifest(_ manifest: BackupManifest, directory: URL) throws {
        try JSONEncoder().encode(manifest).write(to: directory.appendingPathComponent(manifestName), options: .atomic)
    }

    static func verifyPackage(at directory: URL) throws -> BackupManifest {
        let manifestURL = directory.appendingPathComponent(manifestName)
        let manifest = try JSONDecoder().decode(BackupManifest.self, from: Data(contentsOf: manifestURL))
        try manifest.verify(directory.appendingPathComponent(StoreSchema.databaseName))
        return manifest
    }

    static func encrypt(_ directory: URL, into destination: URL, password: String) throws {
        let manifest = try verifyPackage(at: directory)
        var random = [UInt8](repeating: 0, count: saltSize)
        let randomCount = random.count
        guard SecRandomCopyBytes(kSecRandomDefault, randomCount, &random) == errSecSuccess else {
            throw StoreError.database("secure randomness unavailable")
        }
        let salt = Data(random)
        let header = magic + salt
        let key = try deriveKey(password: password, salt: salt)
        let output = try createPrivateFile(destination)
        defer { try? output.close() }
        try output.write(contentsOf: header)
        try seal(JSONEncoder().encode(manifest), index: 0, header: header, key: key, to: output)

        let input = try FileHandle(forReadingFrom: directory.appendingPathComponent(StoreSchema.databaseName))
        defer { try? input.close() }
        var index: UInt64 = 1
        while let bytes = try input.read(upToCount: chunkSize), !bytes.isEmpty {
            try seal(bytes, index: index, header: header, key: key, to: output)
            index += 1
        }
        try output.synchronize()
    }

    static func decrypt(_ source: URL, into directory: URL, password: String) throws -> BackupManifest {
        do {
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            let header = try readExact(magic.count + saltSize, from: input)
            guard header.prefix(magic.count) == magic else { throw StoreError.invalidBackup }
            let key = try deriveKey(password: password, salt: Data(header.suffix(saltSize)))
            let manifestBytes = try open(index: 0, header: header, key: key, from: input, limit: 65_536)
            let manifest = try JSONDecoder().decode(BackupManifest.self, from: manifestBytes)
            guard manifest.formatVersion == BackupManifest.currentFormat,
                  manifest.fileSize > 0,
                  manifest.supportedSchemaRange.contains(manifest.schemaVersion),
                  StoreSchema.supported.contains(manifest.schemaVersion) else { throw StoreError.invalidBackup }

            let database = directory.appendingPathComponent(StoreSchema.databaseName)
            let output = try createPrivateFile(database)
            defer { try? output.close() }
            var remaining = manifest.fileSize
            var index: UInt64 = 1
            while remaining > 0 {
                let expected = Int(min(remaining, UInt64(chunkSize)))
                let bytes = try open(index: index, header: header, key: key, from: input, limit: expected)
                guard bytes.count == expected else { throw StoreError.invalidBackup }
                try output.write(contentsOf: bytes)
                remaining -= UInt64(bytes.count)
                index += 1
            }
            guard try input.read(upToCount: 1)?.isEmpty ?? true else { throw StoreError.invalidBackup }
            try output.synchronize()
            try manifest.verify(database)
            return manifest
        } catch StoreError.passwordRequired {
            throw StoreError.passwordRequired
        } catch {
            throw StoreError.invalidBackup
        }
    }

    private static func deriveKey(password: String, salt: Data) throws -> SymmetricKey {
        let passwordBytes = Array(password.utf8)
        guard !passwordBytes.isEmpty, passwordBytes.count <= 4096 else { throw StoreError.passwordRequired }
        var key = [UInt8](repeating: 0, count: 32)
        let keyCount = key.count
        let status = passwordBytes.withUnsafeBufferPointer { passwordBuffer in
            guard let passwordBase = passwordBuffer.baseAddress else { return Int32(kCCParamError) }
            return salt.withUnsafeBytes { saltBuffer in
                key.withUnsafeMutableBufferPointer { keyBuffer in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        UnsafeRawPointer(passwordBase).assumingMemoryBound(to: Int8.self),
                        passwordBuffer.count,
                        saltBuffer.bindMemory(to: UInt8.self).baseAddress, saltBuffer.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                        keyBuffer.baseAddress, keyCount
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw StoreError.database("backup key derivation failed") }
        return SymmetricKey(data: key)
    }

    private static func seal(
        _ bytes: Data, index: UInt64, header: Data, key: SymmetricKey, to handle: FileHandle
    ) throws {
        let box = try AES.GCM.seal(bytes, using: key, authenticating: header + encoded(index))
        guard let cipher = box.combined else { throw StoreError.invalidBackup }
        try handle.write(contentsOf: encoded(UInt32(cipher.count)))
        try handle.write(contentsOf: cipher)
    }

    private static func open(
        index: UInt64, header: Data, key: SymmetricKey, from handle: FileHandle, limit: Int
    ) throws -> Data {
        let prefix = try readExact(4, from: handle)
        let length = prefix.reduce(0) { ($0 << 8) | Int($1) }
        guard length > frameOverhead, length <= limit + frameOverhead else { throw StoreError.invalidBackup }
        let cipher = try readExact(length, from: handle)
        let box = try AES.GCM.SealedBox(combined: cipher)
        return try AES.GCM.open(box, using: key, authenticating: header + encoded(index))
    }

    private static func readExact(_ size: Int, from handle: FileHandle) throws -> Data {
        var result = Data()
        result.reserveCapacity(size)
        while result.count < size {
            guard let data = try handle.read(upToCount: size - result.count), !data.isEmpty else {
                throw StoreError.invalidBackup
            }
            result.append(data)
        }
        return result
    }

    private static func encoded<T: FixedWidthInteger>(_ integer: T) -> Data {
        withUnsafeBytes(of: integer.bigEndian) { Data($0) }
    }

    private static func createPrivateFile(_ url: URL) throws -> FileHandle {
        guard !FileManager.default.fileExists(atPath: url.path) else { throw StoreError.destinationExists }
        guard FileManager.default.createFile(
            atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]
        ) else { throw StoreError.database("could not create backup file") }
        return try FileHandle(forWritingTo: url)
    }
}
