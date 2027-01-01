import Foundation
import ECSCore
import DictionaryScene

struct SceneBenchOptions {
    var entities: Int = 1_000_000
    var warmup: Int = 1
    var repeats: Int = 3
    var outputDir: String = "Benchmarks/results"
    var seed: UInt64 = 0xC0FFEE
}

struct SceneMetric: Codable {
    var name: String
    var milliseconds: Double
    var entityCount: Int
    var notes: String
}

struct SceneBenchResult: Codable {
    var backend: String
    var requestedEntityCount: Int
    var actualEntityCount: Int
    var measurementLimitNotes: String
    var warmup: Int
    var repeats: Int
    var metrics: [SceneMetric]
    var memory: SceneMemory
    var generatedAt: String
}

struct SceneMemory: Codable {
    var baselineMallocBytes: UInt64
    var loadedMallocBytes: UInt64
    var sceneMallocDeltaBytes: UInt64
}

@main
enum SceneBench {
    static func main() {
        let options = parseArgs()
        try? FileManager.default.createDirectory(atPath: options.outputDir, withIntermediateDirectories: true)

        var target = options.entities
        var limitNotes = "Ran at requested entity count."

        while target >= 10_000 {
            if let result = tryRun(entityCount: target, options: options, limitNotes: limitNotes) {
                writeJSON(result, to: "\(options.outputDir)/dictionary-scene.json")
                fputs("Wrote \(options.outputDir)/dictionary-scene.json\n", stderr)
                printSummary(result)
                return
            }
            if target == options.entities {
                limitNotes = "Could not complete at \(options.entities) entities; reduced count until spawn+movement finished."
            }
            target /= 2
        }

        fputs("Scene benchmark failed even at 10_000 entities.\n", stderr)
        exit(1)
    }

    private static func tryRun(entityCount: Int, options: SceneBenchOptions, limitNotes: String) -> SceneBenchResult? {
        let baseline = MemoryStats.capture()
        autoreleasepool {
            let scene = Scene()
            _ = DictionaryMixedScene.spawn(into: scene, config: SceneConfig(entityCount: entityCount, seed: options.seed))
            _ = MemoryStats.capture()
        }

        for _ in 0..<options.warmup {
            autoreleasepool {
                let warm = Scene()
                _ = DictionaryMixedScene.spawn(
                    into: warm,
                    config: SceneConfig(entityCount: min(entityCount, 20_000), seed: options.seed)
                )
                let movement = MovementSystem()
                warm.addSystem(movement)
                warm.update(deltaTime: 1.0 / 60.0)
            }
        }

        var spawnSamples: [Double] = []
        var moveSamples: [Double] = []

        for _ in 0..<options.repeats {
            var finished = false
            autoreleasepool {
                let scene = Scene()
                let spawnMs = Timing.milliseconds {
                    _ = DictionaryMixedScene.spawn(into: scene, config: SceneConfig(entityCount: entityCount, seed: options.seed))
                }
                spawnSamples.append(spawnMs)

                let sceneForMove = Scene()
                _ = DictionaryMixedScene.spawn(into: sceneForMove, config: SceneConfig(entityCount: entityCount, seed: options.seed))
                sceneForMove.addSystem(MovementSystem())
                let moveMs = Timing.milliseconds {
                    sceneForMove.update(deltaTime: 1.0 / 60.0)
                }
                moveSamples.append(moveMs)
                finished = sceneForMove.entityCount == entityCount
            }
            if !finished { return nil }
        }

        let memoryScene = Scene()
        _ = DictionaryMixedScene.spawn(into: memoryScene, config: SceneConfig(entityCount: entityCount, seed: options.seed))
        let afterLoad = MemoryStats.capture()

        func median(_ xs: [Double]) -> Double {
            Timing.median(xs)
        }

        return SceneBenchResult(
            backend: "dictionary-scene",
            requestedEntityCount: options.entities,
            actualEntityCount: entityCount,
            measurementLimitNotes: entityCount < options.entities ? limitNotes : "Ran at requested entity count.",
            warmup: options.warmup,
            repeats: options.repeats,
            metrics: [
                SceneMetric(
                    name: "spawn_mixed_scene",
                    milliseconds: median(spawnSamples),
                    entityCount: entityCount,
                    notes: "Create entities with existential component arrays (mixed roles)"
                ),
                SceneMetric(
                    name: "movement_system",
                    milliseconds: median(moveSamples),
                    entityCount: entityCount,
                    notes: "MovementSystem over scene.entities with get+update per entity"
                ),
            ],
            memory: SceneMemory(
                baselineMallocBytes: baseline.mallocBytesInUse,
                loadedMallocBytes: afterLoad.mallocBytesInUse,
                sceneMallocDeltaBytes: afterLoad.mallocBytesInUse &- baseline.mallocBytesInUse
            ),
            generatedAt: ISO8601DateFormatter().string(from: Date())
        )
    }
}

func parseArgs() -> SceneBenchOptions {
    var options = SceneBenchOptions()
    var args = Array(CommandLine.arguments.dropFirst())
    while !args.isEmpty {
        let flag = args.removeFirst()
        switch flag {
        case "--entities":
            options.entities = Int(args.removeFirst()) ?? options.entities
        case "--warmup":
            options.warmup = Int(args.removeFirst()) ?? options.warmup
        case "--repeats":
            options.repeats = Int(args.removeFirst()) ?? options.repeats
        case "--out":
            options.outputDir = args.removeFirst()
        default:
            fputs("Unknown flag \(flag)\n", stderr)
            exit(1)
        }
    }
    return options
}

func writeJSON<T: Encodable>(_ value: T, to path: String) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try! encoder.encode(value)
    try! data.write(to: URL(fileURLWithPath: path))
}

func printSummary(_ result: SceneBenchResult) {
    var lines: [String] = []
    lines.append("Dictionary Scene benchmark")
    lines.append("Requested entities: \(result.requestedEntityCount)")
    lines.append("Actual entities: \(result.actualEntityCount)")
    lines.append(result.measurementLimitNotes)
    for metric in result.metrics {
        lines.append("\(metric.name): \(String(format: "%.3f", metric.milliseconds)) ms")
    }
    lines.append("Malloc delta: \(result.memory.sceneMallocDeltaBytes)")
    print(lines.joined(separator: "\n"))
}