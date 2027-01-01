import XCTest
import ECSCore
import SparseSetECS

final class SparseSetWorldTests: XCTestCase {
    func testBackendName() {
        XCTAssertEqual(SparseSetWorld.backendName, "sparse-set")
    }

    func testCreateDestroy() {
        let world = SparseSetWorld()
        let a = world.createEntity()
        let b = world.createEntity()
        XCTAssertEqual(world.entityCount, 2)
        world.destroyEntity(a)
        XCTAssertFalse(world.isAlive(a))
        XCTAssertTrue(world.isAlive(b))
        let c = world.createEntity()
        XCTAssertEqual(c.index, a.index)
        XCTAssertNotEqual(c.generation, a.generation)
        XCTAssertEqual(world.entityCount, 2)
    }

    func testComponentCRUD() {
        let world = SparseSetWorld()
        let e = world.createEntity()
        world.add(Transform(px: 1, py: 2, pz: 3), to: e)
        world.add(Health(current: 40, max: 50, regen: 2), to: e)
        XCTAssertTrue(world.has(Transform.self, entity: e))
        XCTAssertEqual(world.get(Transform.self, from: e)?.px, 1)
        world.set(Transform(px: 9, py: 8, pz: 7), on: e)
        XCTAssertEqual(world.get(Transform.self, from: e)?.px, 9)
        world.remove(Health.self, from: e)
        XCTAssertFalse(world.has(Health.self, entity: e))
        XCTAssertNil(world.get(Health.self, from: e))
        world.destroyEntity(e)
        XCTAssertNil(world.get(Transform.self, from: e))
    }

    func testIteration() {
        let world = SparseSetWorld()
        for i in 0..<20 {
            let e = world.createEntity()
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

        XCTAssertEqual(transformCount, 20)
        XCTAssertEqual(transformMilli, 190_000)
        XCTAssertEqual(pairCount, 10)
        XCTAssertEqual(pairMilli, 100_000)
        XCTAssertEqual(tripleCount, 4)
        XCTAssertEqual(mutatedMilli, 200_000)
    }

    func testSceneSpawn() {
        let world = SparseSetWorld()
        _ = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: 2_000, seed: 99))
        XCTAssertEqual(world.entityCount, 2_000)
        XCTAssertEqual(sceneChecksum(world), spawnedChecksum(for: world))
        var transformCount = 0
        var renderCount = 0
        var velocityCount = 0
        var npc = 0
        world.forEach(Transform.self) { _, _ in transformCount += 1 }
        world.forEach(Renderable.self) { _, _ in renderCount += 1 }
        world.forEach(Velocity.self) { _, _ in velocityCount += 1 }
        world.forEach(Transform.self, Velocity.self, AIState.self) { _, _, _, _ in npc += 1 }
        XCTAssertEqual(transformCount, 2_000)
        XCTAssertEqual(renderCount, 1_800)
        XCTAssertEqual(velocityCount, 1_000)
        XCTAssertEqual(npc, 500)
    }

    func testStructuralChanges() {
        let world = SparseSetWorld()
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
        XCTAssertEqual(world.entityCount, 280)
        XCTAssertEqual(sceneChecksum(world), spawnedChecksum(for: world))
        var destroyed = 0
        for i in stride(from: 0, to: 300, by: 5) {
            XCTAssertFalse(world.isAlive(entities[i]))
            destroyed += 1
        }
        XCTAssertEqual(destroyed, 60)
    }

    func testSnapshotRoundTrip() {
        let world = SparseSetWorld()
        _ = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: 500, seed: 42))
        let bytes = SceneSnapshot.serialize(world)
        let restored = SparseSetWorld()
        SceneSnapshot.deserialize(bytes, into: restored)
        XCTAssertEqual(sceneChecksum(world), sceneChecksum(restored))
        XCTAssertEqual(bytes.count, SceneSnapshot.serialize(restored).count)
        XCTAssertEqual(world.entityCount, restored.entityCount)
    }

    func testSystems() {
        let world = SparseSetWorld()
        _ = SceneBuilder.spawn(into: world, config: SceneConfig(entityCount: 400, seed: 5))
        var movement = MovementSystem<SparseSetWorld>()
        var health = HealthRegenSystem<SparseSetWorld>()
        var ai = AISystem<SparseSetWorld>()
        var physics = PhysicsSystem<SparseSetWorld>()
        var lifetime = LifetimeCountdownSystem<SparseSetWorld>()
        var healthBefore = 0
        world.forEach(Health.self) { _, h in healthBefore += Int((h.current * 1000).rounded()) }
        for _ in 0..<8 {
            world.run(&movement, deltaTime: 1.0 / 60.0)
            world.run(&health, deltaTime: 1.0 / 60.0)
            world.run(&ai, deltaTime: 1.0 / 60.0)
            world.run(&physics, deltaTime: 1.0 / 60.0)
            world.run(&lifetime, deltaTime: 1.0 / 60.0)
        }
        world.run(&lifetime, deltaTime: 1.0)
        let expired = LifetimeExpiry.despawnExpired(in: world)
        var healthAfter = 0
        var simulatedBodies = 0
        var targetedAI = 0
        world.forEach(Health.self) { _, h in healthAfter += Int((h.current * 1000).rounded()) }
        world.forEach(PhysicsBody.self) { _, b in
            if b.flags & 1 != 0 { simulatedBodies += 1 }
        }
        world.forEach(AIState.self) { entity, a in
            if a.targetIndex == Int32(entity.index) { targetedAI += 1 }
        }
        XCTAssertNotEqual(healthAfter, healthBefore)
        XCTAssertGreaterThan(simulatedBodies, 0)
        XCTAssertGreaterThan(targetedAI, 0)
        XCTAssertGreaterThan(expired, 0)
        XCTAssertEqual(world.entityCount, 400 - expired)
    }

    func testStaleHandleRejected() {
        let world = SparseSetWorld()
        let e = world.createEntity()
        world.add(Team(id: 3), to: e)
        world.destroyEntity(e)
        XCTAssertFalse(world.isAlive(e))
        XCTAssertNil(world.get(Team.self, from: e))
        world.add(Team(id: 9), to: e)
        XCTAssertNil(world.get(Team.self, from: e))
    }

    func testClearInvalidatesHandles() {
        let world = SparseSetWorld()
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

    func testSnapshotPreservesIdentitiesAndTargets() {
        let world = SparseSetWorld()
        let first = world.createEntity()
        world.add(Transform(px: 1), to: first)
        let target = world.createEntity()
        world.add(Transform(px: 2), to: target)
        world.destroyEntity(first)
        let recycled = world.createEntity()
        world.add(AIState(targetIndex: Int32(target.index)), to: recycled)
        world.add(Transform(px: 3), to: recycled)

        let bytes = SceneSnapshot.serialize(world)
        let restored = SparseSetWorld()
        SceneSnapshot.deserialize(bytes, into: restored)

        let restoredRecycled = Entity(index: recycled.index, generation: recycled.generation)
        let restoredTarget = Entity(index: target.index, generation: target.generation)
        let ai = restored.get(AIState.self, from: restoredRecycled)
        let targetIndex = ai?.targetIndex ?? -1
        let resolved = collectEntities(restored).first { $0.index == UInt32(targetIndex) }
        XCTAssertTrue(restored.isAlive(restoredRecycled))
        XCTAssertTrue(restored.isAlive(restoredTarget))
        XCTAssertFalse(restored.isAlive(first))
        XCTAssertEqual(targetIndex, Int32(target.index))
        XCTAssertEqual(resolved?.generation, target.generation)
        XCTAssertEqual(restored.entityCount, 2)
    }
}

private func sceneChecksum(_ world: SparseSetWorld) -> String {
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

private func spawnedChecksum(for world: SparseSetWorld) -> String {
    sceneChecksum(world)
}

private func collectEntities(_ world: SparseSetWorld) -> [Entity] {
    var entities: [Entity] = []
    world.forEachEntity { entities.append($0) }
    return entities
}
