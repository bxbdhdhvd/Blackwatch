import XCTest
@testable import BWECS
import BWWorld
import BWMath
import BWJobs
import BWCore

final class ECSTests: XCTestCase {
    func testCreateDestroyAndGeneration() {
        let world = World()
        let a = world.create()
        XCTAssertTrue(world.isAlive(a))
        world.destroy(a)
        XCTAssertFalse(world.isAlive(a))
        let b = world.create()
        XCTAssertEqual(a.index, b.index)
        XCTAssertNotEqual(a.generation, b.generation)
        XCTAssertFalse(world.isAlive(a))
        XCTAssertTrue(world.isAlive(b))
    }

    func testAddRemoveComponentsMovesArchetypes() {
        struct Health: TrivialComponent {
            var value: Int
        }
        struct Armor: TrivialComponent {
            var value: Int
        }

        let world = World()
        world.register(Health.self)
        world.register(Armor.self)
        let entity = world.create()
        world.set(entity, Health(value: 10))
        XCTAssertEqual(world.get(entity, Health.self)?.value, 10)
        world.set(entity, Armor(value: 3))
        XCTAssertEqual(world.get(entity, Armor.self)?.value, 3)
        XCTAssertTrue(world.contains(entity, Health.self))
        world.remove(entity, Health.self)
        XCTAssertFalse(world.contains(entity, Health.self))
        XCTAssertEqual(world.get(entity, Armor.self)?.value, 3)
    }

    func testManagedComponentsSurviveMoves() {
        let world = World()
        let entity = world.create()
        world.set(entity, Name("alpha"))
        world.set(entity, Children([Entity.null]))
        XCTAssertEqual(world.get(entity, Name.self)?.value, "alpha")
        world.remove(entity, Children.self)
        XCTAssertEqual(world.get(entity, Name.self)?.value, "alpha")
        world.destroy(entity)
    }

    func testQueryMatchesRequiredAndExcluded() {
        struct A: TrivialComponent { var v: Int }
        struct B: TrivialComponent { var v: Int }
        struct C: TrivialComponent { var v: Int }

        let world = World()
        world.register(A.self)
        world.register(B.self)
        world.register(C.self)

        let e1 = world.create()
        world.set(e1, A(v: 1))
        world.set(e1, B(v: 2))

        let e2 = world.create()
        world.set(e2, A(v: 3))
        world.set(e2, B(v: 4))
        world.set(e2, C(v: 5))

        let query = world.query().with(A.self).with(B.self).without(C.self).make()
        var seen: [Int] = []
        query.forEach(A.self) { _, a in
            seen.append(a.v)
        }
        XCTAssertEqual(seen, [1])
        XCTAssertEqual(query.entityCount, 1)
    }

    func testCommandsDeferStructuralChanges() {
        struct Marker: TrivialComponent {}
        let world = World()
        world.register(Marker.self)
        let entity = world.create()
        let commands = world.commands()
        var iterated = 0
        world.query().make().forEach { _ in
            iterated += 1
            commands.spawn { spawn in
                spawn.set(Marker())
            }
            commands.destroy(entity)
        }
        XCTAssertEqual(iterated, 1)
        XCTAssertTrue(world.isAlive(entity))
        commands.apply()
        XCTAssertFalse(world.isAlive(entity))
        XCTAssertEqual(world.query(Marker.self).entityCount, 1)
    }

    func testChunkIterationWritesDenseStorage() {
        let world = World()
        WorldRegistration.register(in: world)
        for i in 0..<1000 {
            let entity = world.create()
            world.set(entity, Transform(translation: Float3(Float(i), 0, 0)))
            world.set(entity, Velocity(linear: Float3(1, 0, 0)))
        }
        world.query(Transform.self, Velocity.self).chunks { chunk in
            let transforms = chunk.write(Transform.self)
            let velocities = chunk.read(Velocity.self)
            for i in 0..<chunk.count {
                transforms[i].translation += velocities[i].linear
            }
        }
        var maxX: Float = 0
        world.query(Transform.self).forEach(Transform.self) { _, transform in
            maxX = max(maxX, transform.translation.x)
        }
        XCTAssertEqual(maxX, 1000)
    }

    func testParallelChunksCoverAllEntities() {
        let world = World()
        WorldRegistration.register(in: world)
        for i in 0..<4096 {
            let entity = world.create()
            world.set(entity, Transform(translation: Float3(Float(i), 0, 0)))
        }
        let counter = Counter()
        world.query(Transform.self).parallelChunks(jobs: JobSystem(workerCount: 4)) { chunk in
            counter.add(chunk.count)
        }
        XCTAssertEqual(counter.value, 4096)
    }

    func testSchedulerRunsMovement() {
        let world = World()
        WorldRegistration.register(in: world)
        let entity = world.create()
        world.set(entity, Transform.identity)
        world.set(entity, Velocity(linear: Float3(2, 0, 0)))
        world.set(entity, LocalToWorld())
        let scheduler = Scheduler()
        scheduler.add(MovementSystem())
        scheduler.add(TransformSystem())
        scheduler.run(world: world, dt: 0.5)
        XCTAssertEqual(world.get(entity, Transform.self)?.translation.x ?? -1, 1, accuracy: 0.0001)
        XCTAssertEqual(world.get(entity, LocalToWorld.self)?.matrix.columns.3.x ?? -1, 1, accuracy: 0.0001)
    }

    func testHierarchyParenting() {
        let world = World()
        let parent = world.create()
        let child = world.create()
        world.setParent(child, to: parent)
        XCTAssertEqual(world.get(child, Parent.self)?.entity, parent)
        XCTAssertEqual(world.children(of: parent), [child])
        world.clearParent(child)
        XCTAssertNil(world.get(child, Parent.self))
        XCTAssertTrue(world.children(of: parent).isEmpty)
    }

    func testStreamingLoadsAndUnloadsCells() {
        let world = World()
        WorldRegistration.register(in: world)
        let camera = world.create()
        world.set(camera, WorldPose(.zero))
        world.set(camera, StreamingSource(radiusCells: 1))

        let streamer = WorldStreamer(
            cellSize: 256,
            spawnBudgetPerFrame: 10_000,
            provider: GridCellProvider(instancesPerCell: 2)
        )
        streamer.update(world: world, origin: .zero)
        XCTAssertGreaterThan(streamer.residentCellCount, 0)
        let loaded = world.liveEntityCount
        XCTAssertGreaterThan(loaded, 1)

        world.modify(camera, WorldPose.self) { pose in
            pose.position = WorldPosition(x: 50_000, y: 0, z: 0)
        }
        streamer.update(world: world, origin: WorldPosition(x: 50_000, y: 0, z: 0))
        XCTAssertGreaterThan(streamer.residentCellCount, 0)
        XCTAssertNotEqual(
            streamer.spatial.entities(around: WorldPosition(x: 50_000, y: 0, z: 0).cell(size: 256), radius: 1).count,
            0
        )
    }

    func testFloatingOriginRecentersLocalTransforms() {
        let world = World()
        WorldRegistration.register(in: world)
        let entity = world.create()
        world.set(entity, Transform.identity)
        world.set(entity, WorldPose(WorldPosition(x: 5000, y: 0, z: 0)))
        var origin = FloatingOrigin(threshold: 1000)
        XCTAssertTrue(origin.update(world: world, camera: WorldPosition(x: 5000, y: 0, z: 0)))
        XCTAssertEqual(world.get(entity, Transform.self)?.translation.x ?? -1, 0, accuracy: 0.001)
    }

    func testBitSet512() {
        var bits = BitSet512()
        bits.insert(0)
        bits.insert(63)
        bits.insert(64)
        bits.insert(511)
        XCTAssertTrue(bits.contains(0))
        XCTAssertTrue(bits.contains(63))
        XCTAssertTrue(bits.contains(64))
        XCTAssertTrue(bits.contains(511))
        XCTAssertEqual(bits.indices, [0, 63, 64, 511])
        bits.remove(63)
        XCTAssertFalse(bits.contains(63))
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var value = 0

    func add(_ n: Int) {
        lock.lock()
        value += n
        lock.unlock()
    }
}
