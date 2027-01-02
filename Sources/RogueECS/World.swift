/// Owns every entity, every component, and every system.
///
/// `World` is a class. The editor, the game loop, and every system share
/// one instance. Callers use `spawn`, `despawn`, `despawns`, and the
/// component methods. Sparse-set pools stay private.
public final class World {
    public private(set) var entityCount: Int = 0

    private var names: ContiguousArray<String> = []
    private var versions: ContiguousArray<UInt32> = []
    private var alive: ContiguousArray<UInt8> = []
    private var freeList: ContiguousArray<UInt32> = []
    private var pools: [ObjectIdentifier: AnyComponentPool] = [:]
    private var poolOrder: [ObjectIdentifier] = []
    private var systems: [any System] = []

    public init() {}

    public var systemCount: Int { systems.count }

    /// Creates a living entity and returns its handle.
    ///
    /// A recycled slot keeps its bumped `version`, so old handles stay stale.
    @discardableResult
    public func spawn(name: String = "entity") -> Entity {
        if let index = freeList.popLast() {
            let i = Int(index)
            alive[i] = 1
            names[i] = name
            entityCount += 1
            return Entity(index: index, name: name, version: versions[i])
        }
        let index = UInt32(versions.count)
        names.append(name)
        versions.append(1)
        alive.append(1)
        entityCount += 1
        return Entity(index: index, name: name, version: 1)
    }

    /// Removes one entity and every component attached to it.
    ///
    /// The slot's version increases, so the handle you passed in is stale
    /// afterwards. Returns `false` if the handle was already dead.
    @discardableResult
    public func despawn(_ entity: Entity) -> Bool {
        guard isAlive(entity) else { return false }
        let i = Int(entity.index)
        for key in poolOrder {
            pools[key]?.remove(entity: entity.index)
        }
        alive[i] = 0
        versions[i] &+= 1
        if versions[i] == 0 { versions[i] = 1 }
        names[i] = ""
        freeList.append(entity.index)
        entityCount -= 1
        return true
    }

    /// Removes many entities in one call. Dead or stale handles are skipped.
    public func despawns(_ entities: [Entity]) {
        for entity in entities {
            despawn(entity)
        }
    }

    /// True when this handle still names the living occupant of its slot.
    public func isAlive(_ entity: Entity) -> Bool {
        let i = Int(entity.index)
        guard i < alive.count else { return false }
        return alive[i] == 1 && versions[i] == entity.version
    }

    /// Current handle for a living entity, including the stored name.
    public func entity(at index: UInt32) -> Entity? {
        let i = Int(index)
        guard i < alive.count, alive[i] == 1 else { return nil }
        return Entity(index: index, name: names[i], version: versions[i])
    }

    public func setName(_ name: String, on entity: Entity) {
        guard isAlive(entity) else { return }
        names[Int(entity.index)] = name
    }

    public func forEachEntity(_ body: (Entity) -> Void) {
        for i in alive.indices where alive[i] == 1 {
            body(Entity(index: UInt32(i), name: names[i], version: versions[i]))
        }
    }

    public func add<C: Component>(_ component: C, to entity: Entity) {
        guard isAlive(entity) else { return }
        typedPool(C.self).insert(component, entity: entity.index)
    }

    public func remove<C: Component>(_ type: C.Type, from entity: Entity) {
        guard isAlive(entity) else { return }
        (pools[ObjectIdentifier(type)] as? ComponentPool<C>)?.remove(entity: entity.index)
    }

    public func has<C: Component>(_ type: C.Type, on entity: Entity) -> Bool {
        guard isAlive(entity) else { return false }
        guard let pool = pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return false }
        return pool.contains(entity.index)
    }

    public func get<C: Component>(_ type: C.Type, from entity: Entity) -> C? {
        guard isAlive(entity) else { return nil }
        guard let pool = pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return nil }
        return pool.value(entity: entity.index)
    }

    public func set<C: Component>(_ component: C, on entity: Entity) {
        add(component, to: entity)
    }

    public func addSystem(_ system: any System) {
        systems.append(system)
    }

    /// Runs every system once. Systems registered during this update stay
    /// registered and run on the next frame.
    public func update(deltaTime: Float) {
        let running = systems
        systems.removeAll(keepingCapacity: true)
        for i in running.indices {
            running[i].update(world: self, deltaTime: deltaTime)
        }
        let registeredDuringUpdate = systems
        systems = running
        systems.append(contentsOf: registeredDuringUpdate)
    }

    public func forEachMut<C: Component>(
        _ type: C.Type,
        _ body: (Entity, inout C) -> Void
    ) {
        guard let pool = pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return }
        let n = pool.dense.count
        pool.dense.withUnsafeMutableBufferPointer { dense in
            pool.entities.withUnsafeBufferPointer { owners in
                for d in 0..<n {
                    let index = owners[d]
                    let i = Int(index)
                    let entity = Entity(index: index, name: names[i], version: versions[i])
                    body(entity, &dense[d])
                }
            }
        }
    }

    public func forEach<C: Component>(
        _ type: C.Type,
        _ body: (Entity, C) -> Void
    ) {
        guard let pool = pools[ObjectIdentifier(type)] as? ComponentPool<C> else { return }
        for d in pool.dense.indices {
            let index = pool.entities[d]
            let i = Int(index)
            let entity = Entity(index: index, name: names[i], version: versions[i])
            body(entity, pool.dense[d])
        }
    }

    public func forEachMut<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    ) {
        guard let poolA = pools[ObjectIdentifier(a)] as? ComponentPool<A>,
              let poolB = pools[ObjectIdentifier(b)] as? ComponentPool<B>
        else { return }

        if poolA.count <= poolB.count {
            for d in poolA.dense.indices {
                let index = poolA.entities[d]
                guard let db = poolB.denseIndex(index) else { continue }
                let i = Int(index)
                let entity = Entity(index: index, name: names[i], version: versions[i])
                body(entity, &poolA.dense[d], &poolB.dense[db])
            }
        } else {
            for d in poolB.dense.indices {
                let index = poolB.entities[d]
                guard let da = poolA.denseIndex(index) else { continue }
                let i = Int(index)
                let entity = Entity(index: index, name: names[i], version: versions[i])
                body(entity, &poolA.dense[da], &poolB.dense[d])
            }
        }
    }

    public func forEachMut<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, inout A, inout B, inout C) -> Void
    ) {
        guard let poolA = pools[ObjectIdentifier(a)] as? ComponentPool<A>,
              let poolB = pools[ObjectIdentifier(b)] as? ComponentPool<B>,
              let poolC = pools[ObjectIdentifier(c)] as? ComponentPool<C>
        else { return }

        for d in poolA.dense.indices {
            let index = poolA.entities[d]
            guard let db = poolB.denseIndex(index),
                  let dc = poolC.denseIndex(index)
            else { continue }
            let i = Int(index)
            let entity = Entity(index: index, name: names[i], version: versions[i])
            body(entity, &poolA.dense[d], &poolB.dense[db], &poolC.dense[dc])
        }
    }

    public func componentCount<C: Component>(_ type: C.Type) -> Int {
        (pools[ObjectIdentifier(type)] as? ComponentPool<C>)?.count ?? 0
    }

    private func typedPool<C: Component>(_ type: C.Type) -> ComponentPool<C> {
        let key = ObjectIdentifier(type)
        if let existing = pools[key] as? ComponentPool<C> {
            return existing
        }
        let pool = ComponentPool<C>()
        pools[key] = pool
        poolOrder.append(key)
        return pool
    }
}
