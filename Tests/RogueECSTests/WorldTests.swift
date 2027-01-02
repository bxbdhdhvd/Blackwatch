import XCTest
@testable import RogueECS

private final class RegisterHealthSystem: System {
    var didRegister = false

    func update(world: World, deltaTime: Float) {
        if !didRegister {
            world.addSystem(BumpHealthSystem())
            didRegister = true
        }
    }
}

private struct BumpHealthSystem: System {
    func update(world: World, deltaTime: Float) {
        world.forEachMut(Health.self) { _, health in
            health.current += deltaTime
        }
    }
}

final class WorldTests: XCTestCase {
    func testSpawnCreatesLivingEntityWithNameAndVersion() {
        let world = World()
        let entity = world.spawn(name: "scout")
        XCTAssertEqual(entity.name, "scout")
        XCTAssertEqual(entity.version, 1)
        XCTAssertEqual(world.entityCount, 1)
        XCTAssertTrue(world.isAlive(entity))
        XCTAssertEqual(world.entity(at: entity.index)?.name, "scout")
    }

    func testDespawnRemovesEntityAndComponents() {
        let world = World()
        let entity = world.spawn(name: "grunt")
        world.add(Position(x: 3, y: 4), to: entity)
        XCTAssertTrue(world.despawn(entity))
        XCTAssertEqual(world.entityCount, 0)
        XCTAssertFalse(world.isAlive(entity))
        XCTAssertNil(world.get(Position.self, from: entity))
        XCTAssertFalse(world.has(Position.self, on: entity))
        XCTAssertFalse(world.despawn(entity))
    }

    func testDespawnsRemovesManyEntities() {
        let world = World()
        let a = world.spawn(name: "a")
        let b = world.spawn(name: "b")
        let c = world.spawn(name: "c")
        world.add(Health(), to: a)
        world.add(Health(), to: b)
        world.add(Health(), to: c)
        world.despawns([a, c])
        XCTAssertEqual(world.entityCount, 1)
        XCTAssertFalse(world.isAlive(a))
        XCTAssertTrue(world.isAlive(b))
        XCTAssertFalse(world.isAlive(c))
        XCTAssertNotNil(world.get(Health.self, from: b))
    }

    func testStaleHandleRejectedAfterDespawnAndReuse() {
        let world = World()
        let first = world.spawn(name: "first")
        world.add(Position(x: 1, y: 1), to: first)
        world.despawn(first)

        let reused = world.spawn(name: "second")
        XCTAssertEqual(reused.index, first.index)
        XCTAssertEqual(reused.version, first.version &+ 1)
        XCTAssertFalse(world.isAlive(first))
        XCTAssertTrue(world.isAlive(reused))
        XCTAssertNil(world.get(Position.self, from: first))

        world.add(Position(x: 9, y: 8), to: reused)
        XCTAssertEqual(world.get(Position.self, from: reused), Position(x: 9, y: 8))
        XCTAssertNil(world.get(Position.self, from: first))
    }

    func testAddGetHasRemoveComponent() {
        let world = World()
        let entity = world.spawn(name: "hero")
        XCTAssertFalse(world.has(Velocity.self, on: entity))
        XCTAssertNil(world.get(Velocity.self, from: entity))

        world.add(Velocity(dx: 2, dy: -1), to: entity)
        XCTAssertTrue(world.has(Velocity.self, on: entity))
        XCTAssertEqual(world.get(Velocity.self, from: entity), Velocity(dx: 2, dy: -1))

        world.set(Velocity(dx: 5, dy: 6), on: entity)
        XCTAssertEqual(world.get(Velocity.self, from: entity), Velocity(dx: 5, dy: 6))

        world.remove(Velocity.self, from: entity)
        XCTAssertFalse(world.has(Velocity.self, on: entity))
        XCTAssertNil(world.get(Velocity.self, from: entity))
    }

    func testEditorRenameWritesThroughWorld() {
        let world = World()
        let entity = world.spawn(name: "Unnamed")
        world.setName("Player Spawn", on: entity)
        XCTAssertEqual(world.entity(at: entity.index)?.name, "Player Spawn")
    }

    func testSharedReferenceSeesMutation() {
        let world = World()
        let alias = world
        let entity = world.spawn(name: "shared")
        alias.add(Health(current: 40, maximum: 100, regenPerSecond: 0), to: entity)
        XCTAssertEqual(world.get(Health.self, from: entity)?.current, 40)
        XCTAssertEqual(alias.entityCount, 1)
    }

    func testSystemUpdateMutatesThroughWorld() {
        let world = World()
        let entity = world.spawn(name: "mover")
        world.add(Position(x: 0, y: 0), to: entity)
        world.add(Velocity(dx: 10, dy: 4), to: entity)
        world.add(Health(current: 50, maximum: 100, regenPerSecond: 10), to: entity)
        world.add(AI(state: 0, targetX: 3, targetY: 2, thinkTimer: 0.01), to: entity)
        world.add(Physics(ax: 2, ay: 0, drag: 0), to: entity)
        world.add(Lifetime(remaining: 1), to: entity)
        addGameplaySystems(to: world)

        world.update(deltaTime: 0.5)

        let position = world.get(Position.self, from: entity)
        XCTAssertNotNil(position)
        XCTAssertNotEqual(position?.x, 0)
        XCTAssertNotEqual(position?.y, 0)

        let health = world.get(Health.self, from: entity)
        XCTAssertNotNil(health)
        XCTAssertNotEqual(health?.current, 50)

        let ai = world.get(AI.self, from: entity)
        XCTAssertNotNil(ai)
        XCTAssertNotEqual(ai?.thinkTimer, 0.01)

        let velocity = world.get(Velocity.self, from: entity)
        XCTAssertNotNil(velocity)
        XCTAssertNotEqual(velocity?.dx, 10)

        let lifetime = world.get(Lifetime.self, from: entity)
        XCTAssertEqual(lifetime?.remaining ?? -1, 0.5, accuracy: 0.0001)
        XCTAssertTrue(world.isAlive(entity))
    }

    func testLifetimeExpiryDespawnsThroughUpdate() {
        let world = World()
        let dying = spawnSimulatedEntity(into: world, index: 0, lifetime: 0.1)
        let living = spawnSimulatedEntity(into: world, index: 1, lifetime: 5)
        addGameplaySystems(to: world)
        world.update(deltaTime: 0.2)
        XCTAssertFalse(world.isAlive(dying))
        XCTAssertTrue(world.isAlive(living))
        XCTAssertEqual(world.entityCount, 1)
    }

    func testAddSystemDuringUpdateRunsNextFrame() {
        let world = World()
        let entity = world.spawn(name: "counter")
        world.add(Health(current: 10, maximum: 100, regenPerSecond: 0), to: entity)
        world.addSystem(RegisterHealthSystem())
        XCTAssertEqual(world.systemCount, 1)

        world.update(deltaTime: 1)
        XCTAssertEqual(world.systemCount, 2)
        XCTAssertEqual(world.get(Health.self, from: entity)?.current, 10)

        world.update(deltaTime: 1)
        XCTAssertEqual(world.systemCount, 2)
        XCTAssertEqual(world.get(Health.self, from: entity)?.current, 11)
    }

    func testSnapshotContainsSpawnedState() {
        let world = World()
        _ = spawnSimulatedEntity(into: world, index: 7, lifetime: 3)
        let data = WorldSnapshot.serialize(world)
        XCTAssertGreaterThan(data.count, 16)
        XCTAssertEqual(data.prefix(4), Data([0x55, 0x47, 0x4F, 0x52]))
    }
}
