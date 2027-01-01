import ECSCore

protocol AnyColumn: AnyObject {
    var count: Int { get }
    func swapRemove(_ row: Int)
    func appendRow(from source: AnyColumn, row: Int)
    func removeAll()
}

final class Column<T: Component>: AnyColumn {
    var data: ContiguousArray<T> = []

    var count: Int { data.count }

    func swapRemove(_ row: Int) {
        let last = data.count - 1
        if row != last {
            data[row] = data[last]
        }
        data.removeLast()
    }

    func appendRow(from source: AnyColumn, row: Int) {
        let src = source as! Column<T>
        data.append(src.data[row])
    }

    func removeAll() {
        data.removeAll(keepingCapacity: true)
    }
}

final class Archetype {
    let signature: UInt64
    var entities: ContiguousArray<Entity> = []
    var columns: [Int: AnyColumn] = [:]
    var addEdges: [Int: Int] = [:]
    var removeEdges: [Int: Int] = [:]

    init(signature: UInt64) {
        self.signature = signature
    }
}

struct EntityLocation {
    var archetype: Int32
    var row: Int32
}

/// Backend B: entities grouped by component combination; contiguous columns.
public final class ArchetypeWorld: WorldBackend {
    public static let backendName = "archetype"

    private var generations: ContiguousArray<UInt32> = []
    private var alive: ContiguousArray<UInt8> = []
    private var freeList: ContiguousArray<UInt32> = []
    private var locations: ContiguousArray<EntityLocation> = []
    private var liveCount: Int = 0

    private var archetypes: [Archetype] = []
    private var archetypeIndex: [UInt64: Int] = [:]
    private var columnFactories: [Int: () -> AnyColumn] = [:]

    public var entityCount: Int { liveCount }

    public init() {
        _ = ensureArchetype(signature: 0)
    }

    public func clear() {
        for i in generations.indices {
            if alive[i] == 1 {
                generations[i] &+= 1
                if generations[i] == 0 { generations[i] = 1 }
            }
            alive[i] = 0
            locations[i] = EntityLocation(archetype: -1, row: -1)
        }
        freeList.removeAll(keepingCapacity: true)
        freeList.reserveCapacity(generations.count)
        for i in generations.indices {
            freeList.append(UInt32(i))
        }
        liveCount = 0
        for archetype in archetypes {
            archetype.entities.removeAll(keepingCapacity: true)
            for column in archetype.columns.values { column.removeAll() }
        }
    }

    public func createEntity() -> Entity {
        let empty = archetypes[0]
        let entity: Entity
        if let index = freeList.popLast() {
            alive[Int(index)] = 1
            liveCount += 1
            entity = Entity(index: index, generation: generations[Int(index)])
            locations[Int(index)] = EntityLocation(archetype: 0, row: Int32(empty.entities.count))
        } else {
            let index = UInt32(generations.count)
            generations.append(1)
            alive.append(1)
            liveCount += 1
            entity = Entity(index: index, generation: 1)
            locations.append(EntityLocation(archetype: 0, row: Int32(empty.entities.count)))
        }
        empty.entities.append(entity)
        return entity
    }

    public func restoreEntity(index: UInt32, generation: UInt32) -> Entity {
        ensureSlot(index)
        precondition(alive[Int(index)] == 0, "restoreEntity reused a live slot")
        alive[Int(index)] = 1
        generations[Int(index)] = generation == 0 ? 1 : generation
        liveCount += 1
        let entity = Entity(index: index, generation: generations[Int(index)])
        let empty = archetypes[0]
        locations[Int(index)] = EntityLocation(archetype: 0, row: Int32(empty.entities.count))
        empty.entities.append(entity)
        return entity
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
            locations.append(EntityLocation(archetype: -1, row: -1))
        }
    }

    public func destroyEntity(_ entity: Entity) {
        guard isAlive(entity) else { return }
        removeFromArchetype(entity.index)
        alive[Int(entity.index)] = 0
        generations[Int(entity.index)] &+= 1
        if generations[Int(entity.index)] == 0 { generations[Int(entity.index)] = 1 }
        freeList.append(entity.index)
        liveCount -= 1
        locations[Int(entity.index)] = EntityLocation(archetype: -1, row: -1)
    }

    public func isAlive(_ entity: Entity) -> Bool {
        let i = Int(entity.index)
        return i < generations.count && alive[i] == 1 && generations[i] == entity.generation
    }

    public func add<C: Component>(_ component: C, to entity: Entity) {
        guard isAlive(entity) else { return }
        let cid = componentId(C.self)
        registerFactory(cid, C.self)
        let loc = locations[Int(entity.index)]
        let source = archetypes[Int(loc.archetype)]
        let bit = 1 &<< UInt64(cid)
        if source.signature & bit != 0 {
            let column = source.columns[cid] as! Column<C>
            column.data[Int(loc.row)] = component
            return
        }
        let destIndex = transitionAdd(from: source, componentId: cid)
        let dest = archetypes[destIndex]
        moveSharedComponents(from: source, row: Int(loc.row), to: dest, entity: entity)
        let column = dest.columns[cid] as! Column<C>
        column.data.append(component)
        finishMove(entityIndex: entity.index, source: source, row: Int(loc.row), destIndex: destIndex)
    }

    public func remove<C: Component>(_ type: C.Type, from entity: Entity) {
        guard isAlive(entity) else { return }
        let cid = componentId(type)
        let loc = locations[Int(entity.index)]
        let source = archetypes[Int(loc.archetype)]
        guard source.signature & (1 &<< UInt64(cid)) != 0 else { return }
        let destIndex = transitionRemove(from: source, componentId: cid)
        let dest = archetypes[destIndex]
        moveSharedComponents(from: source, row: Int(loc.row), to: dest, entity: entity)
        finishMove(entityIndex: entity.index, source: source, row: Int(loc.row), destIndex: destIndex)
    }

    public func has<C: Component>(_ type: C.Type, entity: Entity) -> Bool {
        guard isAlive(entity) else { return false }
        let cid = componentId(type)
        let loc = locations[Int(entity.index)]
        return archetypes[Int(loc.archetype)].signature & (1 &<< UInt64(cid)) != 0
    }

    public func get<C: Component>(_ type: C.Type, from entity: Entity) -> C? {
        guard isAlive(entity) else { return nil }
        let cid = componentId(type)
        let loc = locations[Int(entity.index)]
        let archetype = archetypes[Int(loc.archetype)]
        guard archetype.signature & (1 &<< UInt64(cid)) != 0 else { return nil }
        let column = archetype.columns[cid] as! Column<C>
        return column.data[Int(loc.row)]
    }

    public func forEachEntity(_ body: (Entity) -> Void) {
        for archetype in archetypes {
            for entity in archetype.entities {
                body(entity)
            }
        }
    }

    public func forEach<C: Component>(_ type: C.Type, _ body: (Entity, C) -> Void) {
        let cid = componentId(type)
        let bit = 1 &<< UInt64(cid)
        for archetype in archetypes where archetype.signature & bit != 0 {
            let column = archetype.columns[cid] as! Column<C>
            for row in archetype.entities.indices {
                body(archetype.entities[row], column.data[row])
            }
        }
    }

    public func forEachMut<C: Component>(_ type: C.Type, _ body: (Entity, inout C) -> Void) {
        let cid = componentId(type)
        let bit = 1 &<< UInt64(cid)
        for archetype in archetypes where archetype.signature & bit != 0 {
            let column = archetype.columns[cid] as! Column<C>
            for row in archetype.entities.indices {
                body(archetype.entities[row], &column.data[row])
            }
        }
    }

    public func forEach<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, A, B) -> Void
    ) {
        let idA = componentId(a)
        let idB = componentId(b)
        let mask = (1 &<< UInt64(idA)) | (1 &<< UInt64(idB))
        for archetype in archetypes where archetype.signature & mask == mask {
            let colA = archetype.columns[idA] as! Column<A>
            let colB = archetype.columns[idB] as! Column<B>
            for row in archetype.entities.indices {
                body(archetype.entities[row], colA.data[row], colB.data[row])
            }
        }
    }

    public func forEachMut<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    ) {
        let idA = componentId(a)
        let idB = componentId(b)
        let mask = (1 &<< UInt64(idA)) | (1 &<< UInt64(idB))
        for archetype in archetypes where archetype.signature & mask == mask {
            let colA = archetype.columns[idA] as! Column<A>
            let colB = archetype.columns[idB] as! Column<B>
            for row in archetype.entities.indices {
                body(archetype.entities[row], &colA.data[row], &colB.data[row])
            }
        }
    }

    public func forEach<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, A, B, C) -> Void
    ) {
        let idA = componentId(a)
        let idB = componentId(b)
        let idC = componentId(c)
        let mask = (1 &<< UInt64(idA)) | (1 &<< UInt64(idB)) | (1 &<< UInt64(idC))
        for archetype in archetypes where archetype.signature & mask == mask {
            let colA = archetype.columns[idA] as! Column<A>
            let colB = archetype.columns[idB] as! Column<B>
            let colC = archetype.columns[idC] as! Column<C>
            for row in archetype.entities.indices {
                body(archetype.entities[row], colA.data[row], colB.data[row], colC.data[row])
            }
        }
    }

    public func forEachMut<A: Component, B: Component, C: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ c: C.Type,
        _ body: (Entity, inout A, inout B, inout C) -> Void
    ) {
        let idA = componentId(a)
        let idB = componentId(b)
        let idC = componentId(c)
        let mask = (1 &<< UInt64(idA)) | (1 &<< UInt64(idB)) | (1 &<< UInt64(idC))
        for archetype in archetypes where archetype.signature & mask == mask {
            let colA = archetype.columns[idA] as! Column<A>
            let colB = archetype.columns[idB] as! Column<B>
            let colC = archetype.columns[idC] as! Column<C>
            for row in archetype.entities.indices {
                body(archetype.entities[row], &colA.data[row], &colB.data[row], &colC.data[row])
            }
        }
    }

    private func registerFactory<C: Component>(_ cid: Int, _ type: C.Type) {
        if columnFactories[cid] == nil {
            columnFactories[cid] = { Column<C>() }
        }
    }

    private func ensureArchetype(signature: UInt64) -> Int {
        if let existing = archetypeIndex[signature] {
            return existing
        }
        let archetype = Archetype(signature: signature)
        var bits = signature
        var cid = 0
        while bits != 0 {
            if bits & 1 != 0 {
                guard let factory = columnFactories[cid] else {
                    preconditionFailure("missing column factory for component \(cid)")
                }
                archetype.columns[cid] = factory()
            }
            bits >>= 1
            cid += 1
        }
        let index = archetypes.count
        archetypes.append(archetype)
        archetypeIndex[signature] = index
        return index
    }

    private func transitionAdd(from source: Archetype, componentId cid: Int) -> Int {
        if let dest = source.addEdges[cid] { return dest }
        let dest = ensureArchetype(signature: source.signature | (1 &<< UInt64(cid)))
        source.addEdges[cid] = dest
        archetypes[dest].removeEdges[cid] = archetypeIndex[source.signature]
        return dest
    }

    private func transitionRemove(from source: Archetype, componentId cid: Int) -> Int {
        if let dest = source.removeEdges[cid] { return dest }
        let dest = ensureArchetype(signature: source.signature & ~(1 &<< UInt64(cid)))
        source.removeEdges[cid] = dest
        archetypes[dest].addEdges[cid] = archetypeIndex[source.signature]
        return dest
    }

    private func moveSharedComponents(from source: Archetype, row: Int, to dest: Archetype, entity: Entity) {
        dest.entities.append(entity)
        for (cid, column) in source.columns {
            if let destColumn = dest.columns[cid] {
                destColumn.appendRow(from: column, row: row)
            }
        }
    }

    private func finishMove(entityIndex: UInt32, source: Archetype, row: Int, destIndex: Int) {
        swapRemove(from: source, row: row)
        locations[Int(entityIndex)] = EntityLocation(
            archetype: Int32(destIndex),
            row: Int32(archetypes[destIndex].entities.count - 1)
        )
    }

    private func removeFromArchetype(_ index: UInt32) {
        let loc = locations[Int(index)]
        guard loc.archetype >= 0 else { return }
        swapRemove(from: archetypes[Int(loc.archetype)], row: Int(loc.row))
    }

    private func swapRemove(from source: Archetype, row: Int) {
        let last = source.entities.count - 1
        if row != last {
            let moved = source.entities[last]
            source.entities[row] = moved
            locations[Int(moved.index)].row = Int32(row)
        }
        source.entities.removeLast()
        for column in source.columns.values {
            column.swapRemove(row)
        }
    }
}
