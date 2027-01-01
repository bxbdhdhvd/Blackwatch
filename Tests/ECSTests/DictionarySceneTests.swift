import XCTest
import ECSCore
import DictionaryScene

final class DictionarySceneTests: XCTestCase {
    func testCreateDestroyEntity() {
        let scene = Scene()
        let a = scene.createEntity()
        let b = scene.createEntity()
        XCTAssertEqual(scene.entityCount, 2)
        XCTAssertTrue(scene.isAlive(a))
        scene.destroyEntity(a)
        XCTAssertEqual(scene.entityCount, 1)
        XCTAssertFalse(scene.isAlive(a))
        XCTAssertTrue(scene.isAlive(b))
        XCTAssertEqual(scene.entities.count, 1)
    }

    func testComponentCRUD() {
        let scene = Scene()
        let entity = scene.createEntity()
        scene.add(PositionComponent(x: 1, y: 2), to: entity)
        XCTAssertEqual(scene.get(PositionComponent.self, for: entity), PositionComponent(x: 1, y: 2))
        XCTAssertTrue(scene.has(PositionComponent.self, entity: entity))

        scene.add(PositionComponent(x: 3, y: 4), to: entity)
        XCTAssertEqual(scene.get(PositionComponent.self, for: entity), PositionComponent(x: 3, y: 4))

        scene.remove(PositionComponent.self, from: entity)
        XCTAssertNil(scene.get(PositionComponent.self, for: entity))
        XCTAssertFalse(scene.has(PositionComponent.self, entity: entity))
    }

    func testMovementSystemUpdatesPosition() {
        let scene = Scene()
        let entity = scene.createEntity()
        scene.add(PositionComponent(x: 10, y: 20), to: entity)
        scene.add(VelocityComponent(dx: 60, dy: -30), to: entity)
        scene.addSystem(MovementSystem())

        scene.update(deltaTime: 0.5)

        let position = scene.get(PositionComponent.self, for: entity)!
        XCTAssertEqual(position.x, 40, accuracy: 0.001)
        XCTAssertEqual(position.y, 5, accuracy: 0.001)
    }

    func testMovementSystemSkipsEntitiesWithoutVelocity() {
        let scene = Scene()
        let entity = scene.createEntity()
        scene.add(PositionComponent(x: 0, y: 0), to: entity)
        scene.addSystem(MovementSystem())
        scene.update(deltaTime: 1)
        XCTAssertEqual(scene.get(PositionComponent.self, for: entity), PositionComponent(x: 0, y: 0))
    }

    func testUpdateMutatesInPlace() {
        let scene = Scene()
        let entity = scene.createEntity()
        scene.add(VelocityComponent(dx: 1, dy: 1), to: entity)
        scene.update(VelocityComponent.self, for: entity) { v in
            v.dx = 99
        }
        XCTAssertEqual(scene.get(VelocityComponent.self, for: entity)?.dx, 99)
    }
}