import CryptoKit
import Foundation
import ImageIO
import OlympiadCore

public enum ContentError: LocalizedError, Equatable {
    case invalid(String)
    case unreadable(String)
    case conflict(String)
    case unauthorizedReview

    public var errorDescription: String? {
        switch self {
        case .invalid(let issue): issue
        case .unreadable(let path): "Could not read a regular file at \(path)."
        case .conflict(let item): "The content differs from an existing revision of \(item)."
        case .unauthorizedReview: "Only an authorized parent or developer can review content."
        }
    }
}

public struct ValidatedCatalog: Sendable {
    public let manifest: CatalogManifest
    private let assets: [String: Data]

    init(manifest: CatalogManifest, assets: [String: Data]) {
        self.manifest = manifest
        self.assets = assets
    }

    public func assetData() throws -> [String: Data] { assets }
}

public enum ContentImporter {
    private static let manifestLimit = 8 * 1024 * 1024
    private static let assetLimit = 12 * 1024 * 1024
    private static let totalAssetLimit = 80 * 1024 * 1024

    public static func validate(folder: URL) throws -> ValidatedCatalog {
        let files = try LocalFolder(folder)
        let manifestData = try files.read(["manifest.json"], limit: manifestLimit)
        let manifest: CatalogManifest
        do {
            manifest = try JSONDecoder().decode(CatalogManifest.self, from: manifestData)
        } catch {
            throw ContentError.invalid("manifest.json is invalid: \(error)")
        }
        try validateManifest(manifest)
        var assets: [String: Data] = [:]
        var byPath: [String: AssetReference] = [:]
        var totalBytes = 0
        for asset in manifest.problems.flatMap(allAssets) {
            if let previous = byPath[asset.path] {
                guard previous.sha256 == asset.sha256, previous.byteCount == asset.byteCount,
                      previous.mediaType == asset.mediaType else {
                    throw ContentError.invalid("\(asset.path) has inconsistent asset metadata.")
                }
                continue
            }
            let components = try assetPath(asset.path)
            let bytes = try files.read(components, limit: asset.byteCount)
            guard bytes.count == asset.byteCount, digest(bytes) == asset.sha256 else {
                throw ContentError.invalid("\(asset.path) failed its size or SHA-256 integrity check.")
            }
            try validateImage(bytes, asset: asset)
            guard totalBytes <= totalAssetLimit - bytes.count else {
                throw ContentError.invalid("The folder exceeds the total supported image size.")
            }
            totalBytes += bytes.count
            byPath[asset.path] = asset
            assets[asset.sha256] = bytes
        }
        return ValidatedCatalog(manifest: manifest, assets: assets)
    }

    public static func validateManifest(_ manifest: CatalogManifest) throws {
        guard manifest.schemaVersion == 1 else {
            throw ContentError.invalid("manifest.json uses an unsupported schema version.")
        }
        guard manifest.subjectID == "math", validIdentifier(manifest.folderID), present(manifest.title),
              !manifest.tests.isEmpty, !manifest.problems.isEmpty else {
            throw ContentError.invalid("manifest.json requires a math folder ID, title, tests, and problems.")
        }
        try validateContent(
            tests: manifest.tests, problems: manifest.problems, topics: manifest.topics,
            expectedFolderID: manifest.folderID
        )
    }

    static func validateContent(
        tests testRevisions: [TestRevision], problems problemRevisions: [ProblemRevision],
        topics catalogTopics: [Topic], expectedFolderID: String? = nil
    ) throws {
        var topics: [String: Topic] = [:]
        for topic in catalogTopics {
            guard validIdentifier(topic.id), present(topic.label), topics[topic.id] == nil else {
                throw ContentError.invalid("Topic \(topic.id) is invalid or duplicated.")
            }
            topics[topic.id] = topic
        }
        for topic in topics.values {
            var seen: Set<String> = [topic.id]
            var parent = topic.parentID
            while let id = parent {
                guard seen.insert(id).inserted, let ancestor = topics[id] else {
                    throw ContentError.invalid("Topic \(topic.id) has a missing parent or a relationship cycle.")
                }
                parent = ancestor.parentID
            }
        }

        var problems: [ContentRef: ProblemRevision] = [:]
        for problem in problemRevisions {
            let ref = ContentRef(id: problem.id, revision: problem.revision)
            guard validIdentifier(problem.id), problem.revision > 0, problems[ref] == nil,
                  validGrades(problem.grades), present(problem.statement) || !(problem.blocks ?? []).isEmpty,
                  (1...5).contains(problem.difficulty), !problem.hints.isEmpty,
                  problem.hints.allSatisfy(present), present(problem.solution), present(problem.provenance),
                  !problem.topics.isEmpty, Set(problem.topics).count == problem.topics.count,
                  problem.topics.allSatisfy({ topics[$0] != nil }) else {
                throw ContentError.invalid("Problem \(problem.id) revision \(problem.revision) has missing, duplicate, or invalid details.")
            }
            for option in problem.options {
                guard validIdentifier(option.id), present(option.text) || option.figure != nil else {
                    throw ContentError.invalid("Problem \(problem.id) has a choice without an ID or accessible content.")
                }
            }
            do {
                try problem.rule.validate(choiceIDs: problem.options.map(\.id))
            } catch {
                throw ContentError.invalid("Problem \(problem.id) has an invalid answer rule: \(error.localizedDescription)")
            }
            try ((problem.blocks ?? []) + (problem.solutionBlocks ?? [])).forEach { try validateBlock($0, problemID: problem.id) }
            try allAssets(problem).forEach(validateAsset)
            problems[ref] = problem
        }

        var tests = Set<ContentRef>()
        for test in testRevisions {
            let ref = ContentRef(id: test.id, revision: test.revision)
            guard validIdentifier(test.id), test.revision > 0, tests.insert(ref).inserted,
                  validIdentifier(test.folderID), expectedFolderID.map({ $0 == test.folderID }) ?? true,
                  present(test.title), validGrades(test.grades),
                  present(test.provenance ?? ""), !test.problems.isEmpty else {
                throw ContentError.invalid("Test \(test.id) revision \(test.revision) has missing, duplicate, or invalid details.")
            }

            var ids = Set<String>()
            for problemRef in test.problems {
                guard ids.insert(problemRef.id).inserted else {
                    throw ContentError.invalid("Test \(test.id) repeats problem ID \(problemRef.id).")
                }
                guard let problem = problems[problemRef], Set(test.grades).isSubset(of: problem.grades) else {
                    throw ContentError.invalid("Test \(test.id) refers to a missing or grade-ineligible revision of \(problemRef.id).")
                }
            }
        }
    }

    private static func validateBlock(_ block: ContentBlock, problemID: String) throws {
        let isValid: Bool
        switch block.kind {
        case .text:
            isValid = present(block.text ?? "")
        case .math:
            isValid = isSupportedMathML(block.text ?? "") && present(block.accessibilityLabel ?? "")
        case .list:
            isValid = block.items.map { !$0.isEmpty && $0.allSatisfy(present) } ?? false
        case .table:
            if let rows = block.rows, let width = rows.first?.count {
                isValid = width > 0 && rows.allSatisfy { $0.count == width && $0.allSatisfy(present) }
            } else {
                isValid = false
            }
        case .figure:
            isValid = block.figure != nil
        }
        guard isValid else { throw ContentError.invalid("Problem \(problemID) has an invalid content block.") }
    }

    private static func validateAsset(_ asset: AssetReference) throws {
        let path = try assetPath(asset.path)
        let extensionLower = ((path.last ?? "") as NSString).pathExtension.lowercased()
        let validType = (asset.mediaType == "image/png" && extensionLower == "png")
            || (asset.mediaType == "image/jpeg" && ["jpg", "jpeg"].contains(extensionLower))
        guard validType, asset.byteCount > 0, asset.byteCount <= assetLimit,
              isDigest(asset.sha256), present(asset.alt) else {
            throw ContentError.invalid("\(asset.path) has invalid image type, size, SHA-256, or accessibility text.")
        }
    }

    private static func validateImage(_ bytes: Data, asset: AssetReference) throws {
        let expectedType = asset.mediaType == "image/png" ? "public.png" : "public.jpeg"
        guard let imageSource = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetCount(imageSource) == 1,
              CGImageSourceGetType(imageSource).map({ $0 as String }) == expectedType,
              let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...4_096).contains(width), (1...4_096).contains(height),
              width * height <= 12_000_000,
              let decoded = CGImageSourceCreateImageAtIndex(
                  imageSource, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
              ), decoded.width == width, decoded.height == height,
              CGImageSourceGetStatusAtIndex(imageSource, 0) == .statusComplete else {
            throw ContentError.invalid("\(asset.path) is not a complete, supported image within the allowed dimensions.")
        }
    }

    private static func assetPath(_ path: String) throws -> [String] {
        let components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard components.count >= 2, components.first == "assets",
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              !path.contains("\\"), !path.contains(":"),
              !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw ContentError.invalid("Figure path \(path) must refer to a local file beneath assets/.")
        }
        return components
    }

    static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private static func allAssets(_ problem: ProblemRevision) -> [AssetReference] {
        problem.figures + problem.options.compactMap(\.figure) + ((problem.blocks ?? []) + (problem.solutionBlocks ?? [])).compactMap(\.figure)
    }

    private static func present(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func isDigest(_ hash: String) -> Bool {
        hash.utf8.count == 64 && hash.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func validIdentifier(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 128 && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45, 46, 95].contains($0)
        }
    }

    private static func validGrades(_ grades: [Int]) -> Bool {
        !grades.isEmpty && Set(grades).count == grades.count && grades.allSatisfy { (3...8).contains($0) }
    }
}
