import XCTest
@testable import RogueECS

final class ClassWorldTests: XCTestCase {
    func testSpawnDespawnAndStaleHandle() {
        let world = ClassWorld()
        let first = world.spawn(name: "first")
        world.add(Position(x: 1, y: 2), to: first)
        XCTAssertTrue(world.despawn(first))
        XCTAssertFalse(world.isAlive(first))
        XCTAssertNil(world.get(Position.self, from: first))

        let reused = world.spawn(name: "second")
        XCTAssertEqual(reused.index, first.index)
        XCTAssertEqual(reused.version, first.version &+ 1)
        XCTAssertFalse(world.isAlive(first))
        world.add(Position(x: 9, y: 8), to: reused)
        XCTAssertEqual(world.get(Position.self, from: reused), Position(x: 9, y: 8))
    }

    func testDespawnsAndEditorRename() {
        let world = ClassWorld()
        let a = world.spawn(name: "a")
        let b = world.spawn(name: "b")
        world.setName("Hero", on: b)
        XCTAssertEqual(world.entity(at: b.index)?.name, "Hero")
        world.despawns([a])
        XCTAssertFalse(world.isAlive(a))
        XCTAssertTrue(world.isAlive(b))
        XCTAssertEqual(world.entityCount, 1)
    }

    func testSharedReferenceSeesMutation() {
        let world = ClassWorld()
        let alias = world
        let entity = world.spawn(name: "shared")
        alias.add(Health(current: 40, maximum: 100, regenPerSecond: 0), to: entity)
        XCTAssertEqual(world.get(Health.self, from: entity)?.current, 40)
        XCTAssertEqual(alias.entityCount, 1)
    }

    func testSystemUpdateAndDeferredRegistration() {
        let world = ClassWorld()
        let entity = world.spawn(name: "mover")
        world.add(Position(x: 0, y: 0), to: entity)
        world.add(Velocity(dx: 10, dy: 4), to: entity)
        world.add(Lifetime(remaining: 1), to: entity)
        addGameplaySystems(to: world)
        world.update(deltaTime: 0.5)
        XCTAssertNotEqual(world.get(Position.self, from: entity)?.x, 0)
        XCTAssertEqual(world.get(Lifetime.self, from: entity)?.remaining ?? -1, 0.5, accuracy: 0.0001)

        let registering = ClassWorld()
        let healthEntity = registering.spawn(name: "hp")
        registering.add(Health(current: 10, maximum: 100, regenPerSecond: 0), to: healthEntity)
        registering.addSystem(ClassRegisterHealthSystem())
        registering.update(deltaTime: 1)
        XCTAssertEqual(registering.systemCount, 2)
        XCTAssertEqual(registering.get(Health.self, from: healthEntity)?.current, 10)
        registering.update(deltaTime: 1)
        XCTAssertEqual(registering.get(Health.self, from: healthEntity)?.current, 11)
    }
}

private final class ClassRegisterHealthSystem: ClassSystem {
    var didRegister = false

    func update(world: ClassWorld, deltaTime: Float) {
        if !didRegister {
            world.addSystem(ClassBumpHealthSystem())
            didRegister = true
        }
    }
}

private struct ClassBumpHealthSystem: ClassSystem {
    func update(world: ClassWorld, deltaTime: Float) {
        world.forEachMut(Health.self) { _, health in
            health.current += deltaTime
        }
    }
}
