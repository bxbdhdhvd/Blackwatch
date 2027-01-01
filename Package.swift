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
        .executable(name: "ECSBench", targets: ["ECSBench"]),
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
        .executableTarget(
            name: "ECSBench",
            dependencies: ["ECSCore", "SparseSetECS", "ArchetypeECS", "HybridECS"]
        ),
        .testTarget(
            name: "ECSTests",
            dependencies: ["ECSCore", "SparseSetECS", "ArchetypeECS", "HybridECS"]
        ),
    ]
)
