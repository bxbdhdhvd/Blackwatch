import XCTest
import ECSCore
import SparseSetECS
import ArchetypeECS
import HybridECS

final class WorldAgreementTests: XCTestCase {
    func testCreateDestroyAgrees() {
        XCTAssertEqual(createDestroyTrace(SparseSetWorld()), createDestroyTrace(ArchetypeWorld()))
        XCTAssertEqual(createDestroyTrace(SparseSetWorld()), createDestroyTrace(HybridWorld()))
    }

    func testComponentCRUDAgrees() {
        let sparse = componentCRUDTrace(SparseSetWorld())
        XCTAssertEqual(sparse, componentCRUDTrace(ArchetypeWorld()))
        XCTAssertEqual(sparse, componentCRUDTrace(HybridWorld()))
    }

    func testIterationAgrees() {
        let sparse = iterationTrace(SparseSetWorld())
        XCTAssertEqual(sparse, iterationTrace(ArchetypeWorld()))
        XCTAssertEqual(sparse, iterationTrace(HybridWorld()))
    }

    func testSceneSpawnAgrees() {
        let sparse = sceneChecksum(SparseSetWorld(), count: 2_000)
        XCTAssertEqual(sparse, sceneChecksum(ArchetypeWorld(), count: 2_000))
        XCTAssertEqual(sparse, sceneChecksum(HybridWorld(), count: 2_000))
    }

    func testStructuralChangesAgree() {
        let sparse = structuralTrace(SparseSetWorld())
        XCTAssertEqual(sparse, structuralTrace(ArchetypeWorld()))
        XCTAssertEqual(sparse, structuralTrace(HybridWorld()))
    }

    func testSnapshotRoundTripAgrees() {
        let sparseWorld = SparseSetWorld()
        _ = SceneBuilder.spawn(into: sparseWorld, config: SceneConfig(entityCount: 500, seed: 42))
        let bytes = SceneSnapshot.serialize(sparseWorld)

        let archetypeWorld = ArchetypeWorld()
        SceneSnapshot.deserialize(bytes, into: archetypeWorld)
        let hybridWorld = HybridWorld()
        SceneSnapshot.deserialize(bytes, into: hybridWorld)

        XCTAssertEqual(sceneChecksum(sparseWorld, spawned: true), sceneChecksum(archetypeWorld, spawned: true))
        XCTAssertEqual(sceneChecksum(sparseWorld, spawned: true), sceneChecksum(hybridWorld, spawned: true))
        XCTAssertEqual(bytes.count, SceneSnapshot.serialize(archetypeWorld).count)
        XCTAssertEqual(bytes.count, SceneSnapshot.serialize(hybridWorld).count)
    }

    func testSystemsAgree() {
        let sparse = systemTrace(SparseSetWorld())
        XCTAssertEqual(sparse, systemTrace(ArchetypeWorld()))
        XCTAssertEqual(sparse, systemTrace(HybridWorld()))
    }

    func testStaleHandleRejected() {
        checkStale(SparseSetWorld())
        checkStale(ArchetypeWorld())
        checkStale(HybridWorld())
    }

    func testClearInvalidatesHandles() {
        checkClearInvalidates(SparseSetWorld())
        checkClearInvalidates(ArchetypeWorld())
        checkClearInvalidates(HybridWorld())
    }

    func testSnapshotPreservesIdentitiesAndTargets() {
        let sparse = snapshotIdentityTrace(SparseSetWorld())
        XCTAssertEqual(sparse, snapshotIdentityTrace(ArchetypeWorld()))
        XCTAssertEqual(sparse, snapshotIdentityTrace(HybridWorld()))
        XCTAssertTrue(sparse.contains("targetAlive:true"))
        XCTAssertTrue(sparse.contains("staleAlive:false"))
    }
}

private func createDestroyTrace<W: WorldBackend>(_ world: W) -> [String] {
    var log: [String] = []
    let a = world.createEntity()
    let b = world.createEntity()
    log.append("count:\(world.entityCount)")
    world.destroyEntity(a)
    log.append("aliveA:\(world.isAlive(a))")
    log.append("aliveB:\(world.isAlive(b))")
    let c = world.createEntity()
    log.append("recycledIndex:\(c.index == a.index)")
    log.append("newGeneration:\(c.generation != a.generation)")
    log.append("count:\(world.entityCount)")
    return log
}

private func componentCRUDTrace<W: WorldBackend>(_ world: W) -> [String] {
    let e = world.createEntity()
    world.add(Transform(px: 1, py: 2, pz: 3), to: e)
    world.add(Health(current: 40, max: 50, regen: 2), to: e)
    var log: [String] = []
    log.append("hasT:\(world.has(Transform.self, entity: e))")
    log.append("px:\(world.get(Transform.self, from: e)!.px)")
    world.set(Transform(px: 9, py: 8, pz: 7), on: e)
    log.append("px2:\(world.get(Transform.self, from: e)!.px)")
    world.remove(Health.self, from: e)
    log.append("hasH:\(world.has(Health.self, entity: e))")
    log.append("healthNil:\(world.get(Health.self, from: e) == nil)")
    world.destroyEntity(e)
    log.append("getAfterDestroy:\(world.get(Transform.self, from: e) == nil)")
    return log
}

private func iterationTrace<W: WorldBackend>(_ world: W) -> [String] {
    var entities: [Entity] = []
    for i in 0..<20 {
        let e = world.createEntity()
        entities.append(e)
        world.add(Transform(px: Float(i), py: 0, pz: 0), to: e)
        if i % 2 == 0 {
            world.add(Velocity(vx: 1, vy: 0, vz: 0), to: e)
        }
        if i % 3 == 0 {
            world.add(Renderable(meshId: UInt32(i)), to: e)
        }
    }

    var transformMilli = 0
    var transformCount = 0
    world.forEach(Transform.self) { _, t in
        transformMilli += Int((t.px * 1000).rounded())
        transformCount += 1
    }

    var pairCount = 0
    var pairMilli = 0
    world.forEach(Transform.self, Velocity.self) { _, t, v in
        pairCount += 1
        pairMilli += Int(((t.px + v.vx) * 1000).rounded())
    }

    var tripleCount = 0
    world.forEach(Transform.self, Velocity.self, Renderable.self) { _, _, _, _ in
        tripleCount += 1
    }

    world.forEachMut(Transform.self, Velocity.self) { _, t, v in
        t.px += v.vx
    }
    var mutatedMilli = 0
    world.forEach(Transform.self) { _, t in mutatedMilli += Int((t.px * 1000).rounded()) }

    return [
        "tCount:\(transformCount)",
        "tSum:\(transformMilli)",
        "pairCount:\(pairCount)",
        "pairSum:\(pairMilli)",
        "tripleCount:\(tripleCount)",
        "mutated:\(mutatedMilli)",
    ]
}

private func sceneChecksum<W: WorldBackend>(_ world: W, count: Int) -> String {
    _ = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: count, seed: 99))
    return sceneChecksum(world, spawned: true)
}

private func sceneChecksum<W: WorldBackend>(_ world: W, spawned: Bool) -> String {
    _ = spawned
    var transformCount = 0
    var renderCount = 0
    var velocityCount = 0
    var pxMilli = 0
    world.forEach(Transform.self) { _, t in
        transformCount += 1
        pxMilli += Int((t.px * 1000).rounded())
    }
    world.forEach(Renderable.self) { _, _ in renderCount += 1 }
    world.forEach(Velocity.self) { _, _ in velocityCount += 1 }
    var npc = 0
    world.forEach(Transform.self, Velocity.self, AIState.self) { _, _, _, _ in npc += 1 }
    return "e:\(world.entityCount)|t:\(transformCount)|r:\(renderCount)|v:\(velocityCount)|npc:\(npc)|px:\(pxMilli)"
}

private func structuralTrace<W: WorldBackend>(_ world: W) -> String {
    var entities = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: 300, seed: 7))
    for i in stride(from: 0, to: entities.count, by: 5) {
        world.destroyEntity(entities[i])
    }
    var rng = SceneRNG(seed: 123)
    for _ in 0..<40 {
        let e = world.createEntity()
        SceneBuilder.attach(role: .projectile, index: 65, entity: e, world: world, rng: &rng)
        entities.append(e)
    }
    for e in entities where world.isAlive(e) {
        if world.has(Renderable.self, entity: e) && !world.has(Lifetime.self, entity: e) {
            world.add(Lifetime(remaining: 2), to: e)
        }
    }
    for e in entities where world.isAlive(e) {
        if world.has(Lifetime.self, entity: e) && world.has(Health.self, entity: e) == false {
            world.remove(Lifetime.self, from: e)
        }
    }
    return sceneChecksum(world, spawned: true)
}

private func systemTrace<W: WorldBackend>(_ world: W) -> String {
    _ = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: 400, seed: 5))
    var movement = MovementSystem<W>()
    var health = HealthRegenSystem<W>()
    var ai = AISystem<W>()
    var physics = PhysicsSystem<W>()
    var lifetime = LifetimeCountdownSystem<W>()
    for _ in 0..<8 {
        world.run(&movement, deltaTime: 1.0 / 60.0)
        world.run(&health, deltaTime: 1.0 / 60.0)
        world.run(&ai, deltaTime: 1.0 / 60.0)
        world.run(&physics, deltaTime: 1.0 / 60.0)
        world.run(&lifetime, deltaTime: 1.0 / 60.0)
    }
    world.run(&lifetime, deltaTime: 1.0)
    let expired = LifetimeExpiry.despawnExpired(in: world)
    var pxMilli = 0
    var hpMilli = 0
    var aiMilli = 0
    var physMilli = 0
    var lifeMilli = 0
    world.forEach(Transform.self) { _, t in pxMilli += Int(((t.px + t.py + t.pz) * 1000).rounded()) }
    world.forEach(Health.self) { _, h in hpMilli += Int((h.current * 1000).rounded()) }
    world.forEach(AIState.self) { _, a in aiMilli += Int((a.aggression * 1000).rounded()) + Int(a.state) + Int(a.targetIndex) }
    world.forEach(PhysicsBody.self) { _, b in physMilli += Int(b.flags) + Int((b.mass * 1000).rounded()) }
    world.forEach(Lifetime.self) { _, l in lifeMilli += Int((l.remaining * 1000).rounded()) }
    return "px:\(pxMilli)|hp:\(hpMilli)|ai:\(aiMilli)|phys:\(physMilli)|life:\(lifeMilli)|expired:\(expired)|e:\(world.entityCount)"
}

extension WorldBackend {
    fileprivate func forEachEntityCollect() -> [Entity] {
        var entities: [Entity] = []
        forEachEntity { entities.append($0) }
        return entities
    }
}

private func checkStale<W: WorldBackend>(_ world: W) {
    let e = world.createEntity()
    world.add(Team(id: 3), to: e)
    world.destroyEntity(e)
    XCTAssertFalse(world.isAlive(e))
    XCTAssertNil(world.get(Team.self, from: e))
    world.add(Team(id: 9), to: e)
    XCTAssertNil(world.get(Team.self, from: e))
}

private func checkClearInvalidates<W: WorldBackend>(_ world: W) {
    let original = world.createEntity()
    world.add(Transform(px: 4), to: original)
    world.clear()
    XCTAssertFalse(world.isAlive(original))
    XCTAssertEqual(world.entityCount, 0)
    let reused = world.createEntity()
    XCTAssertEqual(reused.index, original.index)
    XCTAssertNotEqual(reused.generation, original.generation)
    XCTAssertFalse(world.isAlive(original))
    XCTAssertNil(world.get(Transform.self, from: original))
}

private func snapshotIdentityTrace<W: WorldBackend>(_ world: W) -> String {
    let first = world.createEntity()
    world.add(Transform(px: 1), to: first)
    let target = world.createEntity()
    world.add(Transform(px: 2), to: target)
    world.destroyEntity(first)
    let recycled = world.createEntity()
    world.add(AIState(targetIndex: Int32(target.index)), to: recycled)
    world.add(Transform(px: 3), to: recycled)

    let bytes = SceneSnapshot.serialize(world)
    let restored = W()
    SceneSnapshot.deserialize(bytes, into: restored)

    let restoredRecycled = Entity(index: recycled.index, generation: recycled.generation)
    let restoredTarget = Entity(index: target.index, generation: target.generation)
    let ai = restored.get(AIState.self, from: restoredRecycled)
    let targetIndex = ai?.targetIndex ?? -1
    let resolved = restored.forEachEntityCollect().first { $0.index == UInt32(targetIndex) }
    return [
        "recycledAlive:\(restored.isAlive(restoredRecycled))",
        "targetAlive:\(restored.isAlive(restoredTarget))",
        "staleAlive:\(restored.isAlive(first))",
        "targetIndex:\(targetIndex)",
        "resolved:\(resolved?.generation ?? 0)",
        "count:\(restored.entityCount)",
    ].joined(separator: "|")
}
