// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Blackwatch",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "RogueECS", targets: ["RogueECS"]),
        .library(name: "Engine", targets: ["Engine"]),
        .executable(name: "RogueBench", targets: ["RogueBench"]),
        .executable(name: "RoguePlay", targets: ["RoguePlay"]),
    ],
    targets: [
        .target(name: "RogueECS"),
        .target(
            name: "Engine",
            dependencies: ["RogueECS"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
            ]
        ),
        .executableTarget(
            name: "RogueBench",
            dependencies: ["RogueECS"]
        ),
        .executableTarget(
            name: "RoguePlay",
            dependencies: ["Engine"]
        ),
        .testTarget(
            name: "RogueECSTests",
            dependencies: ["RogueECS"]
        ),
    ]
)
