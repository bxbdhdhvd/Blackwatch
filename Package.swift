// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Blackwatch",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ECSCore", targets: ["ECSCore"]),
        .library(name: "SparseSetECS", targets: ["SparseSetECS"]),
        .library(name: "ArchetypeECS", targets: ["ArchetypeECS"]),
        .library(name: "HybridECS", targets: ["HybridECS"]),
        .library(name: "DictionaryScene", targets: ["DictionaryScene"]),
        .executable(name: "ECSBench", targets: ["ECSBench"]),
        .executable(name: "SceneBench", targets: ["SceneBench"]),
    ],
    targets: [
        .target(
            name: "ECSCore",
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("Foundation"),
            ]
        ),
        .target(name: "SparseSetECS", dependencies: ["ECSCore"]),
        .target(name: "ArchetypeECS", dependencies: ["ECSCore"]),
        .target(name: "HybridECS", dependencies: ["ECSCore"]),
        .target(name: "DictionaryScene", dependencies: ["ECSCore"]),
        .executableTarget(
            name: "ECSBench",
            dependencies: ["ECSCore", "SparseSetECS", "ArchetypeECS", "HybridECS"]
        ),
        .executableTarget(
            name: "SceneBench",
            dependencies: ["ECSCore", "DictionaryScene"]
        ),
        .testTarget(
            name: "ECSTests",
            dependencies: ["ECSCore", "SparseSetECS", "ArchetypeECS", "HybridECS", "DictionaryScene"]
        ),
    ]
)
