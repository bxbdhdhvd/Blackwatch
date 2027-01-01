import ECSCore

/// Sparse set: dense component arrays plus a sparse entity-to-dense index.
final class ComponentPool<T: Component> {
    var dense: ContiguousArray<T> = []
    var entities: ContiguousArray<UInt32> = []
    var sparse: ContiguousArray<Int32> = []

    @inline(__always)
    func ensureSparse(_ index: UInt32) {
        let needed = Int(index) + 1
        if sparse.count < needed {
            sparse.append(contentsOf: repeatElement(Int32(-1), count: needed - sparse.count))
        }
    }

    @inline(__always)
    func contains(_ index: UInt32) -> Bool {
        let i = Int(index)
        return i < sparse.count && sparse[i] >= 0
    }

    @inline(__always)
    func denseIndex(_ index: UInt32) -> Int? {
        let i = Int(index)
        guard i < sparse.count else { return nil }
        let d = sparse[i]
        return d >= 0 ? Int(d) : nil
    }

    func insert(_ value: T, entity index: UInt32) {
        ensureSparse(index)
        if let d = denseIndex(index) {
            dense[d] = value
            return
        }
        sparse[Int(index)] = Int32(dense.count)
        dense.append(value)
        entities.append(index)
    }

    func remove(entity index: UInt32) {
        guard let d = denseIndex(index) else { return }
        let last = dense.count - 1
        if d != last {
            dense[d] = dense[last]
            let moved = entities[last]
            entities[d] = moved
            sparse[Int(moved)] = Int32(d)
        }
        dense.removeLast()
        entities.removeLast()
        sparse[Int(index)] = -1
    }

    func removeAll() {
        dense.removeAll(keepingCapacity: true)
        entities.removeAll(keepingCapacity: true)
        for i in sparse.indices { sparse[i] = -1 }
    }
}

/// Type-erased pool so the world can destroy every component on an entity.
protocol AnyComponentPool: AnyObject {
    func remove(entity index: UInt32)
    func removeAll()
}

extension ComponentPool: AnyComponentPool {}

/// Backend A: separate dense arrays, sparse entity lookup, direct iteration.
public final class SparseSetWorld: WorldBackend {
    public static let backendName = "sparse-set"

    private var generations: ContiguousArray<UInt32> = []
    private var alive: ContiguousArray<UInt8> = []
    private var freeList: ContiguousArray<UInt32> = []
    private var liveCount: Int = 0

    private var pools: [ObjectIdentifier: AnyComponentPool] = [:]
    private var typedPools: [ObjectIdentifier: AnyObject] = [:]

    public var entityCount: Int { liveCount }

    public init() {}

    public func clear() {
        for i in generations.indices {
            if alive[i] == 1 {
                generations[i] &+= 1
                if generations[i] == 0 { generations[i] = 1 }
            }
            alive[i] = 0
        }
        freeList.removeAll(keepingCapacity: true)
        freeList.reserveCapacity(generations.count)
        for i in generations.indices {
            freeList.append(UInt32(i))
        }
        liveCount = 0
        for pool in pools.values { pool.removeAll() }
    }

    public func createEntity() -> Entity {
        if let index = freeList.popLast() {
            alive[Int(index)] = 1
            liveCount += 1
            return Entity(index: index, generation: generations[Int(index)])
        }
        let index = UInt32(generations.count)
        generations.append(1)
        alive.append(1)
        liveCount += 1
        return Entity(index: index, generation: 1)
    }

    public func restoreEntity(index: UInt32, generation: UInt32) -> Entity {
        ensureSlot(index)
        precondition(alive[Int(index)] == 0, "restoreEntity reused a live slot")
        alive[Int(index)] = 1
        generations[Int(index)] = generation == 0 ? 1 : generation
        liveCount += 1
        return Entity(index: index, generation: generations[Int(index)])
    }

    public func endRestore() {
        freeList.removeAll(keepingCapacity: true)
        for i in alive.indices where alive[i] == 0 {
            freeList.append(UInt32(i))
        }
    }

    private func ensureSlot(_ index: UInt32) {
        while generations.count <= Int(index) {
            generations.append(1)
            alive.append(0)
        }
    }

    public func destroyEntity(_ entity: Entity) {
        guard isAlive(entity) else { return }
        let index = entity.index
        for pool in pools.values {
            pool.remove(entity: index)
        }
        alive[Int(index)] = 0
        generations[Int(index)] &+= 1
        if generations[Int(index)] == 0 { generations[Int(index)] = 1 }
        freeList.append(index)
        liveCount -= 1
    }

    public func isAlive(_ entity: Entity) -> Bool {
        let i = Int(entity.index)
        return i < generations.count && alive[i] == 1 && generations[i] == entity.generation
    }

    public func add<C: Component>(_ component: C, to entity: Entity) {
        guard isAlive(entity) else { return }
        pool(C.self).insert(component, entity: entity.index)
    }

    public func remove<C: Component>(_ type: C.Type, from entity: Entity) {
        guard isAlive(entity) else { return }
        pool(type).remove(entity: entity.index)
    }

    public func has<C: Component>(_ type: C.Type, entity: Entity) -> Bool {
        guard isAlive(entity) else { return false }
        return pool(type).contains(entity.index)
    }

    public func get<C: Component>(_ type: C.Type, from entity: Entity) -> C? {
        guard isAlive(entity) else { return nil }
        let p = pool(type)
        guard let d = p.denseIndex(entity.index) else { return nil }
        return p.dense[d]
    }

    public func forEachEntity(_ body: (Entity) -> Void) {
        for i in generations.indices where alive[i] == 1 {
            body(Entity(index: UInt32(i), generation: generations[i]))
        }
    }

    public func forEach<C: Component>(_ type: C.Type, _ body: (Entity, C) -> Void) {
        let p = pool(type)
        for i in p.dense.indices {
            let index = p.entities[i]
            body(Entity(index: index, generation: generations[Int(index)]), p.dense[i])
        }
    }

    public func forEachMut<C: Component>(_ type: C.Type, _ body: (Entity, inout C) -> Void) {
        let p = pool(type)
        for i in p.dense.indices {
            let index = p.entities[i]
            body(Entity(index: index, generation: generations[Int(index)]), &p.dense[i])
        }
    }

    public func forEach<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, A, B) -> Void
    ) {
        let pa = pool(a)
        let pb = pool(b)
        if pa.dense.count <= pb.dense.count {
            iteratePair(primary: pa, secondary: pb, body: body)
        } else {
            iteratePairSwapped(primary: pb, secondary: pa, body: body)
        }
    }

    public func forEachMut<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    ) {
        let pa = pool(a)
        let pb = pool(b)
        if pa.dense.count <= pb.dense.count {
            for i in pa.dense.indices {
                let index = pa.entities[i]
                guard let jb = pb.denseIndex(index) else { continue }
                body(
                    Entity(index: index, generation: generations[Int(index)]),
                    &pa.dense[i],
                    &pb.dense[jb]
                )
            }
        } else {
            for i in pb.dense.indices {
                let index = pb.entities[i]
                guard let ja = pa.denseIndex(index) else { continue }
                body(
                    Entity(index: index, generation: generations[Int(index)]),
                    &pa.dense[ja],
                    &pb.dense[i]
                )
            }
        }
    }

    public func forEach<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, A, B, C) -> Void
    ) {
        let pa = pool(a)
        let pb = pool(b)
        let pc = pool(c)
        let counts = [pa.dense.count, pb.dense.count, pc.dense.count]
        if counts[0] <= counts[1] && counts[0] <= counts[2] {
            for i in pa.dense.indices {
                let index = pa.entities[i]
                guard let jb = pb.denseIndex(index), let jc = pc.denseIndex(index) else { continue }
                body(Entity(index: index, generation: generations[Int(index)]), pa.dense[i], pb.dense[jb], pc.dense[jc])
            }
        } else if counts[1] <= counts[2] {
            for i in pb.dense.indices {
                let index = pb.entities[i]
                guard let ja = pa.denseIndex(index), let jc = pc.denseIndex(index) else { continue }
                body(Entity(index: index, generation: generations[Int(index)]), pa.dense[ja], pb.dense[i], pc.dense[jc])
            }
        } else {
            for i in pc.dense.indices {
                let index = pc.entities[i]
                guard let ja = pa.denseIndex(index), let jb = pb.denseIndex(index) else { continue }
                body(Entity(index: index, generation: generations[Int(index)]), pa.dense[ja], pb.dense[jb], pc.dense[i])
            }
        }
    }

    public func forEachMut<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, inout A, inout B, inout C) -> Void
    ) {
        let pa = pool(a)
        let pb = pool(b)
        let pc = pool(c)
        let counts = [pa.dense.count, pb.dense.count, pc.dense.count]
        if counts[0] <= counts[1] && counts[0] <= counts[2] {
            for i in pa.dense.indices {
                let index = pa.entities[i]
                guard let jb = pb.denseIndex(index), let jc = pc.denseIndex(index) else { continue }
                body(Entity(index: index, generation: generations[Int(index)]), &pa.dense[i], &pb.dense[jb], &pc.dense[jc])
            }
        } else if counts[1] <= counts[2] {
            for i in pb.dense.indices {
                let index = pb.entities[i]
                guard let ja = pa.denseIndex(index), let jc = pc.denseIndex(index) else { continue }
                body(Entity(index: index, generation: generations[Int(index)]), &pa.dense[ja], &pb.dense[i], &pc.dense[jc])
            }
        } else {
            for i in pc.dense.indices {
                let index = pc.entities[i]
                guard let ja = pa.denseIndex(index), let jb = pb.denseIndex(index) else { continue }
                body(Entity(index: index, generation: generations[Int(index)]), &pa.dense[ja], &pb.dense[jb], &pc.dense[i])
            }
        }
    }

    @inline(__always)
    private func pool<C: Component>(_ type: C.Type) -> ComponentPool<C> {
        let key = ObjectIdentifier(type)
        if let existing = typedPools[key] as? ComponentPool<C> {
            return existing
        }
        let created = ComponentPool<C>()
        typedPools[key] = created
        pools[key] = created
        _ = componentId(type)
        return created
    }

    private func iteratePair<A: Component, B: Component>(
        primary: ComponentPool<A>,
        secondary: ComponentPool<B>,
        body: (Entity, A, B) -> Void
    ) {
        for i in primary.dense.indices {
            let index = primary.entities[i]
            guard let j = secondary.denseIndex(index) else { continue }
            body(Entity(index: index, generation: generations[Int(index)]), primary.dense[i], secondary.dense[j])
        }
    }

    private func iteratePairSwapped<A: Component, B: Component>(
        primary: ComponentPool<B>,
        secondary: ComponentPool<A>,
        body: (Entity, A, B) -> Void
    ) {
        for i in primary.dense.indices {
            let index = primary.entities[i]
            guard let j = secondary.denseIndex(index) else { continue }
            body(Entity(index: index, generation: generations[Int(index)]), secondary.dense[j], primary.dense[i])
        }
    }
}
