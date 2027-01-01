/// Lightweight entity handle. Index selects a slot; generation detects use-after-destroy.
public struct Entity: Hashable, Sendable, Equatable {
    public var index: UInt32
    public var generation: UInt32

    public init(index: UInt32, generation: UInt32) {
        self.index = index
        self.generation = generation
    }

    public static let invalid = Entity(index: .max, generation: 0)
}

/// Marker for data stored on entities. Concrete types should be trivial structs.
public protocol Component: Sendable {}

/// Gameplay or simulation step. Worlds call `update` with a typed world.
public protocol System {
    associatedtype World: WorldBackend
    mutating func update(world: World, deltaTime: Float)
}

/// Shared world surface used by tests, serialization, and the benchmark harness.
/// Each backend implements this with its own storage strategy.
public protocol WorldBackend: AnyObject {
    static var backendName: String { get }

    var entityCount: Int { get }

    init()

    func clear()

    func createEntity() -> Entity
    /// Recreates a snapshotted handle, including unused slots below `index`.
    func restoreEntity(index: UInt32, generation: UInt32) -> Entity
    /// Rebuilds the free list after a batch of `restoreEntity` calls.
    func endRestore()
    func destroyEntity(_ entity: Entity)
    func isAlive(_ entity: Entity) -> Bool

    func add<C: Component>(_ component: C, to entity: Entity)
    func remove<C: Component>(_ type: C.Type, from entity: Entity)
    func has<C: Component>(_ type: C.Type, entity: Entity) -> Bool
    func get<C: Component>(_ type: C.Type, from entity: Entity) -> C?
    func set<C: Component>(_ component: C, on entity: Entity)

    func forEachEntity(_ body: (Entity) -> Void)

    func forEach<C: Component>(_ type: C.Type, _ body: (Entity, C) -> Void)
    func forEachMut<C: Component>(_ type: C.Type, _ body: (Entity, inout C) -> Void)

    func forEach<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, A, B) -> Void
    )
    func forEachMut<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    )

    func forEach<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, A, B, C) -> Void
    )
    func forEachMut<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, inout A, inout B, inout C) -> Void
    )
}

extension WorldBackend {
    public func run<S: System>(_ system: inout S, deltaTime: Float) where S.World == Self {
        system.update(world: self, deltaTime: deltaTime)
    }

    public func set<C: Component>(_ component: C, on entity: Entity) {
        add(component, to: entity)
    }
}
