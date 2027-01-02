// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Blackwatch",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "RogueECS", targets: ["RogueECS"]),
        .executable(name: "RogueBench", targets: ["RogueBench"]),
    ],
    targets: [
        .target(name: "RogueECS"),
        .executableTarget(
            name: "RogueBench",
            dependencies: ["RogueECS"]
        ),
        .testTarget(
            name: "RogueECSTests",
            dependencies: ["RogueECS"]
        ),
    ]
)
