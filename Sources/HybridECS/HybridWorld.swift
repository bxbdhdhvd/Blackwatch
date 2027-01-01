import ECSCore

final class HybridPool<T: Component> {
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

    func insert(_ value: T, entity index: UInt32) -> Bool {
        ensureSparse(index)
        if let d = denseIndex(index) {
            dense[d] = value
            return false
        }
        sparse[Int(index)] = Int32(dense.count)
        dense.append(value)
        entities.append(index)
        return true
    }

    @discardableResult
    func remove(entity index: UInt32) -> Bool {
        guard let d = denseIndex(index) else { return false }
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
        return true
    }

    func removeAll() {
        dense.removeAll(keepingCapacity: true)
        entities.removeAll(keepingCapacity: true)
        for i in sparse.indices { sparse[i] = -1 }
    }
}

protocol AnyHybridPool: AnyObject {
    func removeAny(entity index: UInt32)
    func removeAll()
}

extension HybridPool: AnyHybridPool {
    func removeAny(entity index: UInt32) {
        _ = remove(entity: index)
    }
}

/// Cached match list for a multi-component query mask.
final class QueryCache {
    let mask: UInt64
    var entities: ContiguousArray<UInt32> = []
    var sparse: ContiguousArray<Int32> = []

    init(mask: UInt64) {
        self.mask = mask
    }

    func ensureSparse(_ index: UInt32) {
        let needed = Int(index) + 1
        if sparse.count < needed {
            sparse.append(contentsOf: repeatElement(Int32(-1), count: needed - sparse.count))
        }
    }

    func insert(_ index: UInt32) {
        ensureSparse(index)
        if sparse[Int(index)] >= 0 { return }
        sparse[Int(index)] = Int32(entities.count)
        entities.append(index)
    }

    func remove(_ index: UInt32) {
        let i = Int(index)
        guard i < sparse.count else { return }
        let d = sparse[i]
        guard d >= 0 else { return }
        let dense = Int(d)
        let last = entities.count - 1
        if dense != last {
            let moved = entities[last]
            entities[dense] = moved
            sparse[Int(moved)] = Int32(dense)
        }
        entities.removeLast()
        sparse[i] = -1
    }

    func removeAll() {
        entities.removeAll(keepingCapacity: true)
        for i in sparse.indices { sparse[i] = -1 }
    }
}

/// Backend C: sparse-set storage plus cached query lists for system iteration.
public final class HybridWorld: WorldBackend {
    public static let backendName = "hybrid"

    private var generations: ContiguousArray<UInt32> = []
    private var alive: ContiguousArray<UInt8> = []
    private var freeList: ContiguousArray<UInt32> = []
    private var masks: ContiguousArray<UInt64> = []
    private var liveCount: Int = 0

    private var pools: [ObjectIdentifier: AnyHybridPool] = [:]
    private var typedPools: [ObjectIdentifier: AnyObject] = [:]
    private var caches: [UInt64: QueryCache] = [:]

    public var entityCount: Int { liveCount }

    public init() {}

    public func clear() {
        for i in generations.indices {
            if alive[i] == 1 {
                generations[i] &+= 1
                if generations[i] == 0 { generations[i] = 1 }
            }
            alive[i] = 0
            masks[i] = 0
        }
        freeList.removeAll(keepingCapacity: true)
        freeList.reserveCapacity(generations.count)
        for i in generations.indices {
            freeList.append(UInt32(i))
        }
        liveCount = 0
        for pool in pools.values { pool.removeAll() }
        for cache in caches.values { cache.removeAll() }
    }

    public func createEntity() -> Entity {
        if let index = freeList.popLast() {
            alive[Int(index)] = 1
            masks[Int(index)] = 0
            liveCount += 1
            return Entity(index: index, generation: generations[Int(index)])
        }
        let index = UInt32(generations.count)
        generations.append(1)
        alive.append(1)
        masks.append(0)
        liveCount += 1
        return Entity(index: index, generation: 1)
    }

    public func restoreEntity(index: UInt32, generation: UInt32) -> Entity {
        ensureSlot(index)
        precondition(alive[Int(index)] == 0, "restoreEntity reused a live slot")
        alive[Int(index)] = 1
        masks[Int(index)] = 0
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
            masks.append(0)
        }
    }

    public func destroyEntity(_ entity: Entity) {
        guard isAlive(entity) else { return }
        let index = entity.index
        let oldMask = masks[Int(index)]
        for pool in pools.values {
            pool.removeAny(entity: index)
        }
        masks[Int(index)] = 0
        updateCaches(entity: index, oldMask: oldMask, newMask: 0)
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
        let inserted = pool(C.self).insert(component, entity: entity.index)
        if inserted {
            let old = masks[Int(entity.index)]
            let new = old | componentBit(C.self)
            masks[Int(entity.index)] = new
            updateCaches(entity: entity.index, oldMask: old, newMask: new)
        }
    }

    public func remove<C: Component>(_ type: C.Type, from entity: Entity) {
        guard isAlive(entity) else { return }
        if pool(type).remove(entity: entity.index) {
            let old = masks[Int(entity.index)]
            let new = old & ~componentBit(type)
            masks[Int(entity.index)] = new
            updateCaches(entity: entity.index, oldMask: old, newMask: new)
        }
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
        let cache = cacheFor(componentBit(a) | componentBit(b), types: [componentId(a), componentId(b)])
        let pa = pool(a)
        let pb = pool(b)
        for index in cache.entities {
            guard let ia = pa.denseIndex(index), let ib = pb.denseIndex(index) else { continue }
            body(Entity(index: index, generation: generations[Int(index)]), pa.dense[ia], pb.dense[ib])
        }
    }

    public func forEachMut<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    ) {
        let cache = cacheFor(componentBit(a) | componentBit(b), types: [componentId(a), componentId(b)])
        let pa = pool(a)
        let pb = pool(b)
        for index in cache.entities {
            guard let ia = pa.denseIndex(index), let ib = pb.denseIndex(index) else { continue }
            body(Entity(index: index, generation: generations[Int(index)]), &pa.dense[ia], &pb.dense[ib])
        }
    }

    public func forEach<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, A, B, C) -> Void
    ) {
        let cache = cacheFor(
            componentBit(a) | componentBit(b) | componentBit(c),
            types: [componentId(a), componentId(b), componentId(c)]
        )
        let pa = pool(a)
        let pb = pool(b)
        let pc = pool(c)
        for index in cache.entities {
            guard let ia = pa.denseIndex(index), let ib = pb.denseIndex(index), let ic = pc.denseIndex(index) else { continue }
            body(Entity(index: index, generation: generations[Int(index)]), pa.dense[ia], pb.dense[ib], pc.dense[ic])
        }
    }

    public func forEachMut<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, inout A, inout B, inout C) -> Void
    ) {
        let cache = cacheFor(
            componentBit(a) | componentBit(b) | componentBit(c),
            types: [componentId(a), componentId(b), componentId(c)]
        )
        let pa = pool(a)
        let pb = pool(b)
        let pc = pool(c)
        for index in cache.entities {
            guard let ia = pa.denseIndex(index), let ib = pb.denseIndex(index), let ic = pc.denseIndex(index) else { continue }
            body(
                Entity(index: index, generation: generations[Int(index)]),
                &pa.dense[ia],
                &pb.dense[ib],
                &pc.dense[ic]
            )
        }
    }

    @inline(__always)
    private func pool<C: Component>(_ type: C.Type) -> HybridPool<C> {
        let key = ObjectIdentifier(type)
        if let existing = typedPools[key] as? HybridPool<C> {
            return existing
        }
        let created = HybridPool<C>()
        typedPools[key] = created
        pools[key] = created
        _ = componentId(type)
        return created
    }

    private func cacheFor(_ mask: UInt64, types: [Int]) -> QueryCache {
        if let existing = caches[mask] {
            return existing
        }
        let cache = QueryCache(mask: mask)
        rebuild(cache)
        caches[mask] = cache
        _ = types
        return cache
    }

    private func rebuild(_ cache: QueryCache) {
        cache.removeAll()
        for i in masks.indices where alive[i] == 1 && masks[i] & cache.mask == cache.mask {
            cache.insert(UInt32(i))
        }
    }

    private func updateCaches(entity index: UInt32, oldMask: UInt64, newMask: UInt64) {
        for cache in caches.values {
            let wasMatch = oldMask & cache.mask == cache.mask
            let isMatch = newMask & cache.mask == cache.mask
            if !wasMatch && isMatch {
                cache.insert(index)
            } else if wasMatch && !isMatch {
                cache.remove(index)
            }
        }
    }
}
