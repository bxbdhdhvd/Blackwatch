/// Owns every entity, every component, and every system.
///
/// Callers use `spawn`, `despawn`, `despawns`, and the component methods.
/// Sparse-set pools stay private. A system update walks those pools
/// through `forEach` helpers on `World`.
///
/// `World` is a struct so systems can take `inout World`. Storage lives
/// in a class box and is copied only when two `World` values would
/// otherwise share mutation.
public struct World {
    private final class Storage {
        var entityCount: Int = 0
        var names: ContiguousArray<String> = []
        var versions: ContiguousArray<UInt32> = []
        var alive: ContiguousArray<UInt8> = []
        var freeList: ContiguousArray<UInt32> = []
        var pools: [ObjectIdentifier: AnyComponentPool] = [:]
        var poolOrder: [ObjectIdentifier] = []
        var systems: [any System] = []

        func clone() -> Storage {
            let copy = Storage()
            copy.entityCount = entityCount
            copy.names = names
            copy.versions = versions
            copy.alive = alive
            copy.freeList = freeList
            copy.poolOrder = poolOrder
            copy.systems = systems
            for (key, pool) in pools {
                copy.pools[key] = pool.clone()
            }
            return copy
        }
    }

    private var storage: Storage

    public init() {
        storage = Storage()
    }

    public var entityCount: Int { storage.entityCount }
    public var systemCount: Int { storage.systems.count }

    /// Copies storage now if this `World` shares it with another value.
    /// Call this before timing a mutation so the clock does not include
    /// the copy-on-write clone.
    public mutating func makeUnique() {
        ensureUnique()
    }

    private mutating func ensureUnique() {
        if !isKnownUniquelyReferenced(&storage) {
            storage = storage.clone()
        }
    }

    // MARK: - Entity lifetime

    /// Creates a living entity and returns its handle.
    ///
    /// A recycled slot keeps its bumped `version`, so old handles stay stale.
    @discardableResult
    public mutating func spawn(name: String = "entity") -> Entity {
        ensureUnique()
        if let index = storage.freeList.popLast() {
            let i = Int(index)
            storage.alive[i] = 1
            storage.names[i] = name
            storage.entityCount += 1
            return Entity(index: index, name: name, version: storage.versions[i])
        }
        let index = UInt32(storage.versions.count)
        storage.names.append(name)
        storage.versions.append(1)
        storage.alive.append(1)
        storage.entityCount += 1
        return Entity(index: index, name: name, version: 1)
    }

    /// Removes one entity and every component attached to it.
    ///
    /// The slot's version increases, so the handle you passed in is stale
    /// afterwards. Returns `false` if the handle was already dead.
    @discardableResult
    public mutating func despawn(_ entity: Entity) -> Bool {
        guard isAlive(entity) else { return false }
        ensureUnique()
        let i = Int(entity.index)
        for key in storage.poolOrder {
            storage.pools[key]?.remove(entity: entity.index)
        }
        storage.alive[i] = 0
        storage.versions[i] &+= 1
        if storage.versions[i] == 0 { storage.versions[i] = 1 }
        storage.names[i] = ""
        storage.freeList.append(entity.index)
        storage.entityCount -= 1
        return true
    }

    /// Removes many entities in one call. Dead or stale handles are skipped.
    public mutating func despawns(_ entities: [Entity]) {
        for entity in entities {
            despawn(entity)
        }
    }

    /// True when this handle still names the living occupant of its slot.
    public func isAlive(_ entity: Entity) -> Bool {
        let i = Int(entity.index)
        guard i < storage.alive.count else { return false }
        return storage.alive[i] == 1 && storage.versions[i] == entity.version
    }

    /// Current handle for a living entity, including the stored name.
    public func entity(at index: UInt32) -> Entity? {
        let i = Int(index)
        guard i < storage.alive.count, storage.alive[i] == 1 else { return nil }
        return Entity(index: index, name: storage.names[i], version: storage.versions[i])
    }

    public mutating func setName(_ name: String, on entity: Entity) {
        guard isAlive(entity) else { return }
        ensureUnique()
        storage.names[Int(entity.index)] = name
    }

    public func forEachEntity(_ body: (Entity) -> Void) {
        for i in storage.alive.indices where storage.alive[i] == 1 {
            body(Entity(index: UInt32(i), name: storage.names[i], version: storage.versions[i]))
        }
    }

    // MARK: - Components

    public mutating func add<C: Component>(_ component: C, to entity: Entity) {
        guard isAlive(entity) else { return }
        ensureUnique()
        typedPool(C.self).insert(component, entity: entity.index)
    }

    public mutating func remove<C: Component>(_ type: C.Type, from entity: Entity) {
        guard isAlive(entity) else { return }
        ensureUnique()
        (storage.pools[ObjectIdentifier(type)] as? ComponentPool<C>)?.remove(entity: entity.index)
    }

    public func has<C: Component>(_ type: C.Type, on entity: Entity) -> Bool {
        guard isAlive(entity) else { return false }
        guard let pool = storage.pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return false }
        return pool.contains(entity.index)
    }

    public func get<C: Component>(_ type: C.Type, from entity: Entity) -> C? {
        guard isAlive(entity) else { return nil }
        guard let pool = storage.pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return nil }
        return pool.value(entity: entity.index)
    }

    public mutating func set<C: Component>(_ component: C, on entity: Entity) {
        add(component, to: entity)
    }

    // MARK: - Systems

    public mutating func addSystem(_ system: any System) {
        ensureUnique()
        storage.systems.append(system)
    }

    /// Runs every system once. Systems are lifted out of the world for the
    /// duration of the call so each one can take `world` as `inout`.
    /// A system registered with `addSystem` during this update is kept and
    /// runs on the next frame.
    public mutating func update(deltaTime: Float) {
        ensureUnique()
        let running = storage.systems
        storage.systems.removeAll(keepingCapacity: true)
        for i in running.indices {
            running[i].update(world: &self, deltaTime: deltaTime)
        }
        let registeredDuringUpdate = storage.systems
        storage.systems = running
        storage.systems.append(contentsOf: registeredDuringUpdate)
    }

    // MARK: - Iteration used by systems

    /// Walks the dense Position-style array for one component type and
    /// lets the caller mutate each value.
    public mutating func forEachMut<C: Component>(
        _ type: C.Type,
        _ body: (Entity, inout C) -> Void
    ) {
        ensureUnique()
        guard let pool = storage.pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return }
        let n = pool.dense.count
        pool.dense.withUnsafeMutableBufferPointer { dense in
            pool.entities.withUnsafeBufferPointer { owners in
                for d in 0..<n {
                    let index = owners[d]
                    let i = Int(index)
                    let entity = Entity(
                        index: index,
                        name: storage.names[i],
                        version: storage.versions[i]
                    )
                    body(entity, &dense[d])
                }
            }
        }
    }

    public func forEach<C: Component>(
        _ type: C.Type,
        _ body: (Entity, C) -> Void
    ) {
        guard let pool = storage.pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return }
        for d in pool.dense.indices {
            let index = pool.entities[d]
            let i = Int(index)
            let entity = Entity(index: index, name: storage.names[i], version: storage.versions[i])
            body(entity, pool.dense[d])
        }
    }

    /// Walks entities that have both `A` and `B`. The smaller dense set
    /// is the outer loop; the other type is looked up in its sparse array.
    public mutating func forEachMut<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    ) {
        ensureUnique()
        guard let poolA = storage.pools[ObjectIdentifier(a)] as? ComponentPool<A>,
              let poolB = storage.pools[ObjectIdentifier(b)] as? ComponentPool<B>
        else { return }

        if poolA.count <= poolB.count {
            for d in poolA.dense.indices {
                let index = poolA.entities[d]
                guard let db = poolB.denseIndex(index) else { continue }
                let i = Int(index)
                let entity = Entity(index: index, name: storage.names[i], version: storage.versions[i])
                body(entity, &poolA.dense[d], &poolB.dense[db])
            }
        } else {
            for d in poolB.dense.indices {
                let index = poolB.entities[d]
                guard let da = poolA.denseIndex(index) else { continue }
                let i = Int(index)
                let entity = Entity(index: index, name: storage.names[i], version: storage.versions[i])
                body(entity, &poolA.dense[da], &poolB.dense[d])
            }
        }
    }

    public mutating func forEachMut<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, inout A, inout B, inout C) -> Void
    ) {
        ensureUnique()
        guard let poolA = storage.pools[ObjectIdentifier(a)] as? ComponentPool<A>,
              let poolB = storage.pools[ObjectIdentifier(b)] as? ComponentPool<B>,
              let poolC = storage.pools[ObjectIdentifier(c)] as? ComponentPool<C>
        else { return }

        // Drive from A. Callers that care about speed put a dense type first.
        for d in poolA.dense.indices {
            let index = poolA.entities[d]
            guard let db = poolB.denseIndex(index),
                  let dc = poolC.denseIndex(index)
            else { continue }
            let i = Int(index)
            let entity = Entity(index: index, name: storage.names[i], version: storage.versions[i])
            body(entity, &poolA.dense[d], &poolB.dense[db], &poolC.dense[dc])
        }
    }

    public func componentCount<C: Component>(_ type: C.Type) -> Int {
        (storage.pools[ObjectIdentifier(type)] as? ComponentPool<C>)?.count ?? 0
    }

    // MARK: - Pool bookkeeping

    private func typedPool<C: Component>(_ type: C.Type) -> ComponentPool<C> {
        let key = ObjectIdentifier(type)
        if let existing = storage.pools[key] as? ComponentPool<C> {
            return existing
        }
        let pool = ComponentPool<C>()
        storage.pools[key] = pool
        storage.poolOrder.append(key)
        return pool
    }
}
