import Foundation
import RogueECS
import Darwin

func runClassBench(_ options: Options) {
    let n = options.entities
    print("RogueBench world=class entities=\(n) warmup=\(options.warmup) repeats=\(options.repeats)")

    var results: [String: Any] = [
        "world": "class",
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

    func spawnScene(count: Int, shortLivedFraction: Double) -> (ClassWorld, [Entity]) {
        let world = ClassWorld()
        var handles: [Entity] = []
        handles.reserveCapacity(count)
        let shortLived = Int(Double(count) * shortLivedFraction)
        for i in 0..<count {
            let lifetime: Float = i < shortLived ? 0 : 30
            handles.append(spawnSimulatedEntity(into: world, index: i, lifetime: lifetime))
        }
        return (world, handles)
    }

    func checksum(of world: ClassWorld) -> Double {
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

    var spawnHandles: [Entity] = []
    var spawnWorld = ClassWorld()
    let spawnMeasure = measure(warmup: options.warmup, repeats: options.repeats, setup: {
        spawnWorld = ClassWorld()
        spawnHandles.removeAll(keepingCapacity: true)
    }, body: {
        spawnHandles.reserveCapacity(n)
        for i in 0..<n {
            spawnHandles.append(spawnSimulatedEntity(into: spawnWorld, index: i, lifetime: 30))
        }
    })
    record("spawn", spawnMeasure, extra: ["live_entities": spawnWorld.entityCount])
    spawnWorld = ClassWorld()
    spawnHandles.removeAll(keepingCapacity: false)

    let (world, handles) = spawnScene(count: n, shortLivedFraction: 0)
    precondition(world.entityCount == n)

    let memMalloc0 = mallocInUse()
    let memRss0 = residentBytes()
    var memoryWorld = ClassWorld()
    var memoryHandles: [Entity] = []
    memoryHandles.reserveCapacity(n)
    for i in 0..<n {
        memoryHandles.append(spawnSimulatedEntity(into: memoryWorld, index: i, lifetime: 30))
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
    memoryWorld = ClassWorld()
    memoryHandles.removeAll(keepingCapacity: false)

    let dt: Float = 1.0 / 60.0

    func measureSystem(_ name: String, run: (ClassWorld) -> Void) {
        let measured = measure(warmup: options.warmup, repeats: options.repeats, setup: {}, body: {
            run(world)
        })
        record(name, measured, extra: ["checksum": checksum(of: world), "live_entities": world.entityCount])
    }

    measureSystem("movement") { w in
        ClassMovementSystem().update(world: w, deltaTime: dt)
    }
    measureSystem("multi_component_iteration") { w in
        w.forEachMut(Position.self, Velocity.self, Health.self) { _, position, velocity, health in
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            health.current += 0.001
        }
    }
    measureSystem("health") { w in
        ClassHealthSystem().update(world: w, deltaTime: dt)
    }
    measureSystem("ai") { w in
        ClassAISystem().update(world: w, deltaTime: dt)
    }
    measureSystem("physics") { w in
        ClassPhysicsSystem().update(world: w, deltaTime: dt)
    }
    measureSystem("lifetime_countdown") { w in
        ClassLifetimeCountdownSystem().update(world: w, deltaTime: dt)
    }

    do {
        var samples: [Double] = []
        func once() -> (Double, Int) {
            let (w, _) = spawnScene(count: n, shortLivedFraction: 0.1)
            let system = ClassLifetimeExpirySystem()
            let ms = timeOnce {
                system.update(world: w, deltaTime: dt)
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
            let (w, hs) = spawnScene(count: n, shortLivedFraction: 0)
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
            let (w, hs) = spawnScene(count: n, shortLivedFraction: 0)
            return timeOnce {
                w.despawns(hs)
            }
        }
        for _ in 0..<options.warmup { _ = once() }
        for _ in 0..<options.repeats { samples.append(once()) }
        record("despawns", (median(samples), samples), extra: ["removed": n])
    }

    addGameplaySystems(to: world)
    measureSystem("full_update") { w in
        w.update(deltaTime: dt)
    }

    _ = handles

    if let path = options.outPath {
        let url = URL(fileURLWithPath: path)
        try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try! JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys])
        try! data.write(to: url)
        print("wrote \(path)")
    }
}
