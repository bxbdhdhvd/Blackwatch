import Foundation
import ECSCore
import SparseSetECS
import ArchetypeECS
import HybridECS

struct Options {
    var backend: String = "all"
    var entities: Int = 500_000
    var warmup: Int = 2
    var repeats: Int = 5
    var outputDir: String = "Benchmarks/results"
    var seed: UInt64 = 0xC0FFEE
}

struct MetricSample: Codable {
    var name: String
    var milliseconds: Double
    var throughputPerSecond: Double
    var notes: String
}

struct MemorySample: Codable {
    var baselineResidentBytes: UInt64
    var loadedResidentBytes: UInt64
    var baselinePhysFootprintBytes: UInt64
    var loadedPhysFootprintBytes: UInt64
    var baselineMallocBytes: UInt64
    var loadedMallocBytes: UInt64
    var sceneResidentDeltaBytes: UInt64
    var scenePhysFootprintDeltaBytes: UInt64
    var sceneMallocDeltaBytes: UInt64
}

struct StorageSample: Codable {
    var snapshotBytes: Int
    var serializeMilliseconds: Double
    var deserializeMilliseconds: Double
    var path: String
}

struct BackendResult: Codable {
    var backend: String
    var entityCount: Int
    var renderableCount: Int
    var warmup: Int
    var repeats: Int
    var cpu: [MetricSample]
    var memory: MemorySample
    var storage: StorageSample
    var gpu: GPUTimings
    var cpuRenderPackMilliseconds: Double
}

struct ComparisonFile: Codable {
    var generatedAt: String
    var entityCount: Int
    var hostNotes: String
    var backends: [BackendResult]
}

@main
enum ECSBench {
    static func main() {
        let options = parseArgs()
        SceneComponents.registerAll()

        let backends: [String]
        if options.backend == "all" {
            backends = ["sparse-set", "archetype", "hybrid"]
        } else {
            backends = [options.backend]
        }

        if options.backend == "all" {
            var results: [BackendResult] = []
            for backend in backends {
                fputs("Launching isolated process for \(backend)...\n", stderr)
                let status = runChild(backend: backend, options: options)
                if status != 0 {
                    fputs("Child benchmark failed for \(backend) with status \(status)\n", stderr)
                    exit(status)
                }
                let path = "\(options.outputDir)/\(canonicalBackend(backend)).json"
                let data = try! Data(contentsOf: URL(fileURLWithPath: path))
                results.append(try! JSONDecoder().decode(BackendResult.self, from: data))
            }
            let comparison = ComparisonFile(
                generatedAt: isoNow(),
                entityCount: options.entities,
                hostNotes: hostNotes() + " Each backend ran in its own process so memory samples are isolated.",
                backends: results
            )
            writeJSON(comparison, to: "\(options.outputDir)/raw.json")
            let summary = renderSummary(comparison)
            let summaryPath = "\(options.outputDir)/comparison.md"
            try! summary.write(toFile: summaryPath, atomically: true, encoding: .utf8)
            print(summary)
            return
        }

        fputs("Running \(options.backend) with \(options.entities) entities...\n", stderr)
        let result: BackendResult
        switch options.backend {
        case "sparse-set", "sparse":
            result = run(SparseSetWorld.self, options: options)
        case "archetype":
            result = run(ArchetypeWorld.self, options: options)
        case "hybrid":
            result = run(HybridWorld.self, options: options)
        default:
            fputs("Unknown backend \(options.backend)\n", stderr)
            exit(1)
        }
        writeJSON(result, to: "\(options.outputDir)/\(result.backend).json")
    }
}

func canonicalBackend(_ name: String) -> String {
    switch name {
    case "sparse", "sparse-set": return "sparse-set"
    default: return name
    }
}

func runChild(backend: String, options: Options) -> Int32 {
    let process = Process()
    let exe = CommandLine.arguments[0]
    if exe.hasPrefix("/") {
        process.executableURL = URL(fileURLWithPath: exe)
    } else {
        process.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(exe)
    }
    process.arguments = [
        "--backend", canonicalBackend(backend),
        "--entities", String(options.entities),
        "--warmup", String(options.warmup),
        "--repeats", String(options.repeats),
        "--out", options.outputDir,
    ]
    try! process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

func parseArgs() -> Options {
    var options = Options()
    var args = Array(CommandLine.arguments.dropFirst())
    while !args.isEmpty {
        let flag = args.removeFirst()
        switch flag {
        case "--backend":
            options.backend = args.removeFirst()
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
    try? FileManager.default.createDirectory(atPath: options.outputDir, withIntermediateDirectories: true)
    return options
}

func run<W: WorldBackend>(_ type: W.Type, options: Options) -> BackendResult {
    // Dedicated memory pass on a fresh process image, before warmup inflates RSS.
    let memoryBaseline = MemoryStats.capture()
    var memoryWorld: W? = W()
    _ = SceneBuilder.spawn(into: memoryWorld!, config: SceneConfig(entityCount: options.entities, seed: options.seed))
    let memoryLoaded = MemoryStats.capture()
    memoryWorld = nil

    let memory = MemorySample(
        baselineResidentBytes: memoryBaseline.residentBytes,
        loadedResidentBytes: memoryLoaded.residentBytes,
        baselinePhysFootprintBytes: memoryBaseline.physFootprintBytes,
        loadedPhysFootprintBytes: memoryLoaded.physFootprintBytes,
        baselineMallocBytes: memoryBaseline.mallocBytesInUse,
        loadedMallocBytes: memoryLoaded.mallocBytesInUse,
        sceneResidentDeltaBytes: memoryLoaded.residentBytes &- memoryBaseline.residentBytes,
        scenePhysFootprintDeltaBytes: memoryLoaded.physFootprintBytes &- memoryBaseline.physFootprintBytes,
        sceneMallocDeltaBytes: memoryLoaded.mallocBytesInUse &- memoryBaseline.mallocBytesInUse
    )

    // Warmup spawn + iterate so later samples see a hot allocator.
    for _ in 0..<options.warmup {
        let warm = W()
        _ = SceneBuilder.spawn(into: warm, config: SceneConfig(entityCount: min(options.entities, 50_000), seed: options.seed))
        warm.forEachMut(Transform.self) { _, t in t.px += 0.0001 }
    }

    var spawnSamples: [Double] = []
    var iterateTransform: [Double] = []
    var iterateMove: [Double] = []
    var iterateTriple: [Double] = []
    var iterateHealth: [Double] = []
    var iterateAI: [Double] = []
    var iteratePhysics: [Double] = []
    var iterateLifetime: [Double] = []
    var lifetimeExpiry: [Double] = []
    var randomGet: [Double] = []
    var structural: [Double] = []
    var serializeTimes: [Double] = []
    var deserializeTimes: [Double] = []
    var packTimes: [Double] = []

    var lastWorld: W?
    var lastEntities: [Entity] = []
    var snapshot = Data()
    var renderableCount = 0
    for _ in 0..<options.repeats {
        let world = W()
        var entities: [Entity] = []
        let spawnMs = Timing.milliseconds {
            entities = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: options.entities, seed: options.seed))
        }
        spawnSamples.append(spawnMs)

        iterateTransform.append(Timing.milliseconds {
            world.forEachMut(Transform.self) { _, t in
                t.px += 0.0001
            }
        })

        var movement = MovementSystem<W>()
        iterateMove.append(Timing.milliseconds {
            world.run(&movement, deltaTime: 1.0 / 60.0)
        })

        iterateTriple.append(Timing.milliseconds {
            world.forEachMut(Transform.self, Velocity.self, Renderable.self) { _, t, v, r in
                t.py += v.vy * 0.0001
                r.lod = r.lod
            }
        })

        var health = HealthRegenSystem<W>()
        iterateHealth.append(Timing.milliseconds {
            world.run(&health, deltaTime: 1.0 / 60.0)
        })

        var ai = AISystem<W>()
        iterateAI.append(Timing.milliseconds {
            world.run(&ai, deltaTime: 1.0 / 60.0)
        })

        var physics = PhysicsSystem<W>()
        iteratePhysics.append(Timing.milliseconds {
            world.run(&physics, deltaTime: 1.0 / 60.0)
        })

        var lifetime = LifetimeCountdownSystem<W>()
        iterateLifetime.append(Timing.milliseconds {
            world.run(&lifetime, deltaTime: 1.0 / 60.0)
        })

        lifetimeExpiry.append(Timing.milliseconds {
            // One-second step so a slice of projectile lifetimes actually expire.
            world.run(&lifetime, deltaTime: 1.0)
            _ = LifetimeExpiry.despawnExpired(in: world)
        })

        var rng = SceneRNG(seed: 99)
        randomGet.append(Timing.milliseconds {
            var sink: Float = 0
            for _ in 0..<100_000 {
                let pick = Int(rng.nextUInt32() % UInt32(entities.count))
                if let t = world.get(Transform.self, from: entities[pick]) {
                    sink += t.px
                }
            }
            if sink == .infinity { print(sink) }
        })

        structural.append(Timing.milliseconds {
            applyStructuralChanges(world: world, entities: &entities, seed: options.seed)
        })

        let serMs = Timing.milliseconds {
            snapshot = SceneSnapshot.serialize(world)
        }
        serializeTimes.append(serMs)

        let restored = W()
        deserializeTimes.append(Timing.milliseconds {
            SceneSnapshot.deserialize(snapshot, into: restored)
        })

        var packed: [InstanceRecord] = []
        packTimes.append(Timing.milliseconds {
            packed = RenderPack.packInstances(from: world)
        })
        renderableCount = packed.count

        lastWorld = world
        lastEntities = entities
        _ = lastWorld
        _ = lastEntities
    }

    let snapshotPath = "\(options.outputDir)/\(W.backendName)-snapshot.bin"
    try! snapshot.write(to: URL(fileURLWithPath: snapshotPath))

    let packWorld = lastWorld!
    let instances = RenderPack.packInstances(from: packWorld)
    let gpu = MetalRenderPath.measure(instances: instances, repeats: max(3, options.repeats))

    let n = Double(options.entities)
    func metric(_ name: String, _ samples: [Double], ops: Double, notes: String) -> MetricSample {
        let ms = Timing.median(samples)
        let throughput = ms > 0 ? ops / (ms / 1000.0) : 0
        return MetricSample(name: name, milliseconds: ms, throughputPerSecond: throughput, notes: notes)
    }

    return BackendResult(
        backend: W.backendName,
        entityCount: options.entities,
        renderableCount: renderableCount,
        warmup: options.warmup,
        repeats: options.repeats,
        cpu: [
            metric("spawn_scene", spawnSamples, ops: n, notes: "Create entities and attach role components"),
            metric("iterate_transform", iterateTransform, ops: n, notes: "Single-component mutable iteration"),
            metric("iterate_movement", iterateMove, ops: n, notes: "Transform+Velocity system; only matching entities do work"),
            metric("iterate_transform_velocity_renderable", iterateTriple, ops: n, notes: "Three-component mutable iteration"),
            metric("health_mutation", iterateHealth, ops: n, notes: "HealthRegenSystem: combat tick plus regen"),
            metric("ai_mutation", iterateAI, ops: n, notes: "AISystem: cooldown, stance, target, aggression"),
            metric("physics_mutation", iteratePhysics, ops: n, notes: "PhysicsSystem: friction, gravity, body flags"),
            metric("lifetime_countdown", iterateLifetime, ops: n, notes: "LifetimeCountdownSystem at 1/60 s"),
            metric("lifetime_expiry", lifetimeExpiry, ops: n, notes: "1.0 s lifetime step, then despawn remaining <= 0"),
            metric("random_get_transform", randomGet, ops: 100_000, notes: "100k random Transform lookups"),
            metric("structural_changes", structural, ops: n, notes: "Despawn 5%, spawn replacements, add/remove Lifetime"),
        ],
        memory: memory,
        storage: StorageSample(
            snapshotBytes: snapshot.count,
            serializeMilliseconds: Timing.median(serializeTimes),
            deserializeMilliseconds: Timing.median(deserializeTimes),
            path: snapshotPath
        ),
        gpu: gpu,
        cpuRenderPackMilliseconds: Timing.median(packTimes)
    )
}

func applyStructuralChanges<W: WorldBackend>(world: W, entities: inout [Entity], seed: UInt64) {
    let despawnTarget = max(1, entities.count / 20)
    var despawned = 0
    var i = 0
    while despawned < despawnTarget && i < entities.count {
        let entity = entities[i]
        if world.isAlive(entity) {
            world.destroyEntity(entity)
            despawned += 1
        }
        i += 1
    }

    var rng = SceneRNG(seed: seed &+ 17)
    for n in 0..<despawnTarget {
        let entity = world.createEntity()
        SceneBuilder.attach(role: .projectile, index: 65 + n, entity: entity, world: world, rng: &rng)
        entities.append(entity)
    }

    var added = 0
    let addTarget = max(1, entities.count / 20)
    for entity in entities where world.isAlive(entity) {
        if added >= addTarget { break }
        if world.has(Transform.self, entity: entity) && !world.has(Lifetime.self, entity: entity) {
            world.add(Lifetime(remaining: 3), to: entity)
            added += 1
        }
    }

    var removed = 0
    for entity in entities where world.isAlive(entity) {
        if removed >= addTarget { break }
        if world.has(Lifetime.self, entity: entity) && EntityRole.role(forEntityIndex: Int(entity.index)) != .projectile {
            world.remove(Lifetime.self, from: entity)
            removed += 1
        }
    }
}

func writeJSON<T: Encodable>(_ value: T, to path: String) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try! encoder.encode(value)
    try! data.write(to: URL(fileURLWithPath: path))
}

func isoNow() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.string(from: Date())
}

func hostNotes() -> String {
    var sys = utsname()
    uname(&sys)
    let machine = withUnsafePointer(to: &sys.machine) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
    }
    return "macOS release build, machine \(machine), Swift ECS comparison. GPU device is reported in each backend result."
}

func renderSummary(_ comparison: ComparisonFile) -> String {
    func cpu(_ backend: BackendResult, _ name: String) -> MetricSample {
        backend.cpu.first { $0.name == name }!
    }
    func winnerCPU(_ name: String) -> String {
        comparison.backends.min { cpu($0, name).milliseconds < cpu($1, name).milliseconds }!.backend
    }
    func winnerMem() -> String {
        comparison.backends.min { $0.memory.sceneMallocDeltaBytes < $1.memory.sceneMallocDeltaBytes }!.backend
    }
    func winnerStorage() -> String {
        let sizes = Set(comparison.backends.map(\.storage.snapshotBytes))
        if sizes.count == 1 { return "tie (common snapshot format)" }
        return comparison.backends.min { $0.storage.snapshotBytes < $1.storage.snapshotBytes }!.backend
    }
    func winnerSerialize() -> String {
        comparison.backends.min { $0.storage.serializeMilliseconds < $1.storage.serializeMilliseconds }!.backend
    }
    func winnerDeserialize() -> String {
        comparison.backends.min { $0.storage.deserializeMilliseconds < $1.storage.deserializeMilliseconds }!.backend
    }
    func winnerPack() -> String {
        comparison.backends.min { $0.cpuRenderPackMilliseconds < $1.cpuRenderPackMilliseconds }!.backend
    }

    var lines: [String] = []
    lines.append("# Blackwatch ECS comparison")
    lines.append("")
    lines.append("Large-scene benchmark of Sparse Set, Archetype, and Hybrid ECS backends.")
    lines.append("")
    lines.append("- Entities: \(comparison.entityCount)")
    lines.append("- Generated: \(comparison.generatedAt)")
    lines.append("- Build: release (`swift build -c release`)")
    lines.append("- \(comparison.hostNotes)")
    lines.append("")
    lines.append("## Headline winners")
    lines.append("")
    lines.append("| Metric | Winner |")
    lines.append("| --- | --- |")
    lines.append("| Spawn scene | \(winnerCPU("spawn_scene")) |")
    lines.append("| Single-component iteration | \(winnerCPU("iterate_transform")) |")
    lines.append("| Movement system (Transform+Velocity) | \(winnerCPU("iterate_movement")) |")
    lines.append("| Three-component iteration | \(winnerCPU("iterate_transform_velocity_renderable")) |")
    lines.append("| Health mutation | \(winnerCPU("health_mutation")) |")
    lines.append("| AI mutation | \(winnerCPU("ai_mutation")) |")
    lines.append("| Physics mutation | \(winnerCPU("physics_mutation")) |")
    lines.append("| Lifetime countdown | \(winnerCPU("lifetime_countdown")) |")
    lines.append("| Lifetime expiry despawn | \(winnerCPU("lifetime_expiry")) |")
    lines.append("| Random component get | \(winnerCPU("random_get_transform")) |")
    lines.append("| Structural changes | \(winnerCPU("structural_changes")) |")
    lines.append("| Scene malloc delta | \(winnerMem()) |")
    lines.append("| Snapshot size | \(winnerStorage()) |")
    lines.append("| Serialize snapshot | \(winnerSerialize()) |")
    lines.append("| Deserialize snapshot | \(winnerDeserialize()) |")
    lines.append("| CPU render pack | \(winnerPack()) |")
    lines.append("")
    lines.append("## CPU (median wall time)")
    lines.append("")
    lines.append("| Operation | Sparse Set ms | Archetype ms | Hybrid ms |")
    lines.append("| --- | ---: | ---: | ---: |")
    let names = [
        "spawn_scene",
        "iterate_transform",
        "iterate_movement",
        "iterate_transform_velocity_renderable",
        "health_mutation",
        "ai_mutation",
        "physics_mutation",
        "lifetime_countdown",
        "lifetime_expiry",
        "random_get_transform",
        "structural_changes",
    ]
    for name in names {
        let cells = comparison.backends.map { String(format: "%.3f", cpu($0, name).milliseconds) }
        lines.append("| \(name) | \(cells.joined(separator: " | ")) |")
    }
    lines.append("")
    lines.append("## Memory (loaded scene)")
    lines.append("")
    lines.append("Memory is sampled once per isolated process immediately after loading the scene, before warmup.")
    lines.append("")
    lines.append("| Backend | RSS loaded | RSS delta | Phys footprint delta | Malloc delta |")
    lines.append("| --- | ---: | ---: | ---: | ---: |")
    for backend in comparison.backends {
        let m = backend.memory
        lines.append("| \(backend.backend) | \(m.loadedResidentBytes) | \(m.sceneResidentDeltaBytes) | \(m.scenePhysFootprintDeltaBytes) | \(m.sceneMallocDeltaBytes) |")
    }
    lines.append("")
    lines.append("## Storage (serialized snapshot)")
    lines.append("")
    lines.append("| Backend | Bytes on disk | Serialize ms | Deserialize ms |")
    lines.append("| --- | ---: | ---: | ---: |")
    for backend in comparison.backends {
        let s = backend.storage
        lines.append("| \(backend.backend) | \(s.snapshotBytes) | \(String(format: "%.3f", s.serializeMilliseconds)) | \(String(format: "%.3f", s.deserializeMilliseconds)) |")
    }
    lines.append("")
    lines.append("Snapshot size uses one common binary format, so disk bytes measure scene content. Serialize/deserialize time measures how each backend walks and rebuilds storage.")
    lines.append("")
    lines.append("## GPU / render prep")
    lines.append("")
    if let first = comparison.backends.first {
        if first.gpu.available {
            lines.append("Metal device: \(first.gpu.deviceName). The ECS itself is CPU-side. GPU numbers are upload + a compute pass over packed Transform+Renderable instances.")
            lines.append("")
            lines.append("| Backend | CPU pack ms | GPU upload ms | GPU compute ms | Instances |")
            lines.append("| --- | ---: | ---: | ---: | ---: |")
            for backend in comparison.backends {
                lines.append("| \(backend.backend) | \(String(format: "%.3f", backend.cpuRenderPackMilliseconds)) | \(String(format: "%.3f", backend.gpu.uploadMilliseconds)) | \(String(format: "%.3f", backend.gpu.computeMilliseconds)) | \(backend.gpu.instanceCount) |")
            }
            lines.append("")
            lines.append(first.gpu.notes)
        } else {
            lines.append("GPU measurement was not available: \(first.gpu.notes)")
            lines.append("CPU-side render packing times are still reported.")
            lines.append("")
            lines.append("| Backend | CPU pack ms |")
            lines.append("| --- | ---: |")
            for backend in comparison.backends {
                lines.append("| \(backend.backend) | \(String(format: "%.3f", backend.cpuRenderPackMilliseconds)) |")
            }
        }
    }
    lines.append("")
    lines.append("## Interpretation")
    lines.append("")
    lines.append("On this \(comparison.entityCount)-entity mixed scene:")
    lines.append("")
    lines.append("- Spawn winner: \(winnerCPU("spawn_scene")). Structural-change winner: \(winnerCPU("structural_changes")). Sparse-set storage avoids archetype moves; archetype add/remove copies an entity into another table.")
    lines.append("- Single-component iteration winner: \(winnerCPU("iterate_transform")). Movement-system winner: \(winnerCPU("iterate_movement")). Three-component winner: \(winnerCPU("iterate_transform_velocity_renderable")).")
    lines.append("- Health winner: \(winnerCPU("health_mutation")). AI winner: \(winnerCPU("ai_mutation")). Physics winner: \(winnerCPU("physics_mutation")). Lifetime countdown winner: \(winnerCPU("lifetime_countdown")). Lifetime expiry winner: \(winnerCPU("lifetime_expiry")).")
    lines.append("- Memory winner (malloc delta): \(winnerMem()). Contiguous archetype columns avoid a sparse index per component type.")
    lines.append("- Serialize winner: \(winnerSerialize()). Deserialize winner: \(winnerDeserialize()). Snapshot size: \(winnerStorage()).")
    lines.append("- CPU render-pack winner: \(winnerPack()). Hybrid pays extra sparse lookups while gathering Transform+Renderable.")
    lines.append("")
    lines.append("Sparse Set iterates a dense array for one component and probes other sets for joins. Archetype stores matching entities in contiguous columns and pays for structural moves. Hybrid keeps sparse-set storage and caches query membership, then still looks up each cached entity in the component pools.")
    lines.append("")
    lines.append("## Measurement limits")
    lines.append("")
    lines.append("- GPU: the ECS is CPU-side. This VM exposes an Apple Paravirtual Metal device with unified memory. Reported GPU times are a shared-buffer memcpy plus a trivial compute kernel over packed instances, not a full render pass. Upload/compute differences across backends are small because they consume the already packed array. The backend-sensitive GPU-adjacent cost is CPU render packing.")
    lines.append("- Numbers are from one Apple Silicon macOS VM in release mode. They compare these three Swift implementations, not a fully tuned production engine.")
    lines.append("- Random-get times are close; treat that metric as near-parity unless a later run separates them.")
    lines.append("")
    lines.append("Raw per-backend JSON is in this directory.")
    lines.append("")
    return lines.joined(separator: "\n")
}
