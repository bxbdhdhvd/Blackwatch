import Foundation
import RogueECS
import Darwin

struct Options {
    var entities: Int = 1_000_000
    var warmup: Int = 2
    var repeats: Int = 5
    var outPath: String? = nil
    var world: String = "struct"
}

func parseOptions() -> Options {
    var options = Options()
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
            options.outPath = args.removeFirst()
        case "--world":
            options.world = args.removeFirst()
        default:
            fputs("Unknown argument \(flag)\n", stderr)
            exit(2)
        }
    }
    return options
}

func nowNanos() -> UInt64 {
    clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
}

func milliseconds(from start: UInt64, to end: UInt64) -> Double {
    Double(end &- start) / 1_000_000.0
}

func median(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    let mid = sorted.count / 2
    if sorted.count % 2 == 0 {
        return (sorted[mid - 1] + sorted[mid]) / 2
    }
    return sorted[mid]
}

func mallocInUse() -> UInt64 {
    var stats = malloc_statistics_t()
    malloc_zone_statistics(malloc_default_zone(), &stats)
    return UInt64(stats.size_in_use)
}

func residentBytes() -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), rebound, &count)
        }
    }
    guard kr == KERN_SUCCESS else { return 0 }
    return info.resident_size
}

func spawnScene(count: Int, shortLivedFraction: Double) -> (World, [Entity]) {
    var world = World()
    var handles: [Entity] = []
    handles.reserveCapacity(count)
    let shortLived = Int(Double(count) * shortLivedFraction)
    for i in 0..<count {
        let lifetime: Float = i < shortLived ? 0 : 30
        handles.append(spawnSimulatedEntity(into: &world, index: i, lifetime: lifetime))
    }
    return (world, handles)
}

func checksum(of world: World) -> Double {
    var sum: Double = 0
    world.forEach(Position.self) { _, position in
        sum += Double(position.x) + Double(position.y)
    }
    world.forEach(Health.self) { _, health in
        sum += Double(health.current)
    }
    world.forEach(Lifetime.self) { _, lifetime in
        sum += Double(lifetime.remaining)
    }
    world.forEach(Velocity.self) { _, velocity in
        sum += Double(velocity.dx) + Double(velocity.dy)
    }
    return sum
}

func timeOnce(_ body: () -> Void) -> Double {
    let start = nowNanos()
    body()
    return milliseconds(from: start, to: nowNanos())
}

func measure(warmup: Int, repeats: Int, setup: () -> Void, body: () -> Void) -> (median: Double, samples: [Double]) {
    for _ in 0..<warmup {
        setup()
        body()
    }
    var samples: [Double] = []
    samples.reserveCapacity(repeats)
    for _ in 0..<repeats {
        setup()
        samples.append(timeOnce(body))
    }
    return (median(samples), samples)
}

func runBench() {
    let options = parseOptions()
    let n = options.entities
    if options.world == "class" {
        runClassBench(options)
        return
    }

    print("RogueBench world=struct entities=\(n) warmup=\(options.warmup) repeats=\(options.repeats)")

    var results: [String: Any] = [
        "entities": n,
        "warmup": options.warmup,
        "repeats": options.repeats,
    ]

    func record(_ name: String, _ measured: (median: Double, samples: [Double]), extra: [String: Any] = [:]) {
        let sampleText = measured.samples.map { String(format: "%.3f", $0) }.joined(separator: ",")
        print(String(format: "%@ median_ms=%.3f samples=%@", name, measured.median, sampleText))
        var row: [String: Any] = [
            "median_ms": measured.median,
            "samples_ms": measured.samples,
        ]
        for (k, v) in extra { row[k] = v }
        results[name] = row
    }

    var spawnHandles: [Entity] = []
    var spawnWorld = World()
    let spawnMeasure = measure(warmup: options.warmup, repeats: options.repeats, setup: {
        spawnWorld = World()
        spawnHandles.removeAll(keepingCapacity: true)
    }, body: {
        spawnHandles.reserveCapacity(n)
        for i in 0..<n {
            spawnHandles.append(spawnSimulatedEntity(into: &spawnWorld, index: i, lifetime: 30))
        }
    })
    record("spawn", spawnMeasure, extra: ["live_entities": spawnWorld.entityCount])
    spawnWorld = World()
    spawnHandles.removeAll(keepingCapacity: false)

    var (world, handles) = spawnScene(count: n, shortLivedFraction: 0)
    precondition(world.entityCount == n)

    let memMalloc0 = mallocInUse()
    let memRss0 = residentBytes()
    var memoryWorld = World()
    var memoryHandles: [Entity] = []
    memoryHandles.reserveCapacity(n)
    for i in 0..<n {
        memoryHandles.append(spawnSimulatedEntity(into: &memoryWorld, index: i, lifetime: 30))
    }
    let memMalloc1 = mallocInUse()
    let memRss1 = residentBytes()
    results["memory"] = [
        "malloc_before_bytes": Int(memMalloc0),
        "malloc_after_bytes": Int(memMalloc1),
        "malloc_delta_bytes": Int(memMalloc1) - Int(memMalloc0),
        "rss_before_bytes": Int(memRss0),
        "rss_after_bytes": Int(memRss1),
        "rss_delta_bytes": Int(memRss1) - Int(memRss0),
        "live_entities": memoryWorld.entityCount,
    ]
    print("memory malloc_delta_bytes=\(Int(memMalloc1) - Int(memMalloc0)) rss_delta_bytes=\(Int(memRss1) - Int(memRss0))")

    let snapshotStart = nowNanos()
    let snapshot = WorldSnapshot.serialize(memoryWorld)
    let snapshotMs = milliseconds(from: snapshotStart, to: nowNanos())
    results["snapshot"] = [
        "bytes": snapshot.count,
        "serialize_ms": snapshotMs,
    ]
    print("snapshot bytes=\(snapshot.count) serialize_ms=\(String(format: "%.3f", snapshotMs))")
    memoryWorld = World()
    memoryHandles.removeAll(keepingCapacity: false)

    let dt: Float = 1.0 / 60.0

    func measureSystem(_ name: String, run: (inout World) -> Void) {
        var local = world
        local.makeUnique()
        let measured = measure(warmup: options.warmup, repeats: options.repeats, setup: {
            local = world
            // `world` stays alive, so the copy shares Storage. Force the
            // clone here, before the clock starts, so system timings do
            // not include copy-on-write.
            local.makeUnique()
        }, body: {
            run(&local)
        })
        let after = checksum(of: local)
        record(name, measured, extra: ["checksum": after, "live_entities": local.entityCount])
    }

    measureSystem("movement") { w in
        let system = MovementSystem()
        system.update(world: &w, deltaTime: dt)
    }

    measureSystem("multi_component_iteration") { w in
        w.forEachMut(Position.self, Velocity.self, Health.self) { _, position, velocity, health in
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            health.current += 0.001
        }
    }

    measureSystem("health") { w in
        let system = HealthSystem()
        system.update(world: &w, deltaTime: dt)
    }

    measureSystem("ai") { w in
        let system = AISystem()
        system.update(world: &w, deltaTime: dt)
    }

    measureSystem("physics") { w in
        let system = PhysicsSystem()
        system.update(world: &w, deltaTime: dt)
    }

    measureSystem("lifetime_countdown") { w in
        let system = LifetimeCountdownSystem()
        system.update(world: &w, deltaTime: dt)
    }

    do {
        var samples: [Double] = []
        func once() -> (Double, Int) {
            var (w, _) = spawnScene(count: n, shortLivedFraction: 0.1)
            let system = LifetimeExpirySystem()
            let ms = timeOnce {
                system.update(world: &w, deltaTime: dt)
            }
            return (ms, w.entityCount)
        }
        for _ in 0..<options.warmup { _ = once() }
        var remaining = 0
        for _ in 0..<options.repeats {
            let (ms, live) = once()
            samples.append(ms)
            remaining = live
        }
        record("lifetime_expiry", (median(samples), samples), extra: [
            "expired_fraction": 0.1,
            "live_after": remaining,
        ])
    }

    do {
        var samples: [Double] = []
        func once() -> Double {
            var (w, hs) = spawnScene(count: n, shortLivedFraction: 0)
            return timeOnce {
                for entity in hs {
                    w.despawn(entity)
                }
            }
        }
        for _ in 0..<options.warmup { _ = once() }
        for _ in 0..<options.repeats { samples.append(once()) }
        record("despawn", (median(samples), samples), extra: ["removed": n])
    }

    do {
        var samples: [Double] = []
        func once() -> Double {
            var (w, hs) = spawnScene(count: n, shortLivedFraction: 0)
            return timeOnce {
                w.despawns(hs)
            }
        }
        for _ in 0..<options.warmup { _ = once() }
        for _ in 0..<options.repeats { samples.append(once()) }
        record("despawns", (median(samples), samples), extra: ["removed": n])
    }

    addGameplaySystems(to: &world)
    measureSystem("full_update") { w in
        w.update(deltaTime: dt)
    }

    _ = handles
    _ = checksum(of: world)

    if let path = options.outPath {
        let url = URL(fileURLWithPath: path)
        try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try! JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys])
        try! data.write(to: url)
        print("wrote \(path)")
    }
}

runBench()
