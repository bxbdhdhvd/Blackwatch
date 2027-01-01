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
    ],
    targets: [
        .target(
            name: "ECSCore",
            linkerSettings: [
                .linkedFramework("Foundation"),
            ]
        ),
        .target(name: "SparseSetECS", dependencies: ["ECSCore"]),
        .testTarget(
            name: "ECSTests",
            dependencies: ["ECSCore", "SparseSetECS"]
        ),
    ]
)
