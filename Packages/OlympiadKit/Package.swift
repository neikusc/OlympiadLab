// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OlympiadKit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "OlympiadCore", targets: ["OlympiadCore"]),
        .library(name: "OlympiadPersistence", targets: ["OlympiadPersistence"]),
        .library(name: "OlympiadContent", targets: ["OlympiadContent"]),
    ],
    targets: [
        .target(name: "OlympiadCore"),
        .target(name: "OlympiadPersistence", dependencies: ["OlympiadCore"], linkerSettings: [.linkedLibrary("sqlite3")]),
        .target(name: "OlympiadContent", dependencies: ["OlympiadCore"]),
        .testTarget(name: "OlympiadCoreTests", dependencies: ["OlympiadCore"]),
        .testTarget(name: "OlympiadPersistenceTests", dependencies: ["OlympiadPersistence", "OlympiadCore", "OlympiadContent"]),
        .testTarget(name: "OlympiadContentTests", dependencies: ["OlympiadContent"]),
    ]
)
