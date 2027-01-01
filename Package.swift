// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Blackwatch",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .tvOS(.v17),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "BlackwatchEngine", targets: ["BWEngine"]),
        .library(name: "BWECS", targets: ["BWECS"]),
        .library(name: "BWWorld", targets: ["BWWorld"]),
        .executable(name: "Blackwatch", targets: ["Blackwatch"]),
        .executable(name: "BlackwatchBench", targets: ["BlackwatchBench"]),
    ],
    targets: [
        .target(name: "BWCore"),
        .target(name: "BWMath", dependencies: ["BWCore"]),
        .target(name: "BWMemory", dependencies: ["BWCore"]),
        .target(name: "BWJobs", dependencies: ["BWCore"]),
        .target(
            name: "BWECS",
            dependencies: ["BWCore", "BWMemory", "BWJobs"]
        ),
        .target(
            name: "BWWorld",
            dependencies: ["BWCore", "BWMath", "BWECS", "BWJobs"]
        ),
        .target(
            name: "BWPlatform",
            dependencies: ["BWCore", "BWMath"]
        ),
        .target(
            name: "BWRender",
            dependencies: ["BWCore", "BWMath", "BWPlatform"]
        ),
        .target(
            name: "BWEngine",
            dependencies: [
                "BWCore",
                "BWMath",
                "BWMemory",
                "BWJobs",
                "BWECS",
                "BWWorld",
                "BWPlatform",
                "BWRender",
            ]
        ),
        .executableTarget(
            name: "Blackwatch",
            dependencies: ["BWEngine", "BWWorld", "BWECS", "BWMath"]
        ),
        .executableTarget(
            name: "BlackwatchBench",
            dependencies: ["BWECS", "BWWorld", "BWJobs", "BWMath", "BWCore"]
        ),
        .testTarget(
            name: "BWECSTests",
            dependencies: ["BWECS", "BWWorld", "BWJobs", "BWMath", "BWCore"]
        ),
    ]
)
