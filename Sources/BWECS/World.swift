import BWCore
import BWJobs

/// Simulation database. Structural changes are exclusive; queries may run in parallel if they do not overlap writes.
public final class World: @unchecked Sendable {
    public let registry = ComponentRegistry()
    public private(set) var tick: UInt32 = 1
    public private(set) var liveEntityCount: Int = 0

    var archetypes: [Archetype] = []
    private var archetypeBySignature: [BitSet512: UInt32] = [:]
    private var records: [EntityRecord] = []
    private var freeList: [UInt32] = []
    private var queryCache: [QuerySignature: [UInt32]] = [:]
    private var resources: [ObjectIdentifier: any Sendable] = [:]
    public private(set) var isIterating: Bool = false

    public init() {
        registerBuiltins()
        _ = ensureArchetype(BitSet512())
    }

    public var archetypeCount: Int { archetypes.count }

    public func register<T: TrivialComponent>(_ type: T.Type = T.self) {
        registry.register(type)
    }

    public func register<T: Component>(_ type: T.Type = T.self) {
        registry.register(type)
    }

    public func beginFrame() {
        tick &+= 1
        if tick == 0 { tick = 1 }
    }

    // MARK: - Entities

    @discardableResult
    public func create() -> Entity {
        precondition(!isIterating, "Cannot create entities while iterating; use Commands")
        let index: UInt32
        if let recycled = freeList.popLast() {
            index = recycled
        } else {
            index = UInt32(records.count)
            records.append(EntityRecord())
        }

        var record = records[Int(index)]
        if record.generation == 0 { record.generation = 1 }
        record.alive = true
        let entity = Entity(index: index, generation: record.generation)
        let empty = archetypes[0]
        let row = empty.appendUninitialized(entity)
        record.archetype = empty.id
        record.row = UInt32(row)
        records[Int(index)] = record
        liveEntityCount += 1
        return entity
    }

    public func destroy(_ entity: Entity) {
        precondition(!isIterating, "Cannot destroy entities while iterating; use Commands")
        guard isAlive(entity) else { return }
        let record = records[Int(entity.index)]
        let archetype = archetypes[Int(record.archetype)]
        let moved = archetype.destroyRow(Int(record.row), tick: tick)
        if let moved {
            records[Int(moved.index)].row = record.row
        }
        records[Int(entity.index)].alive = false
        records[Int(entity.index)].generation &+= 1
        if records[Int(entity.index)].generation == 0 {
            records[Int(entity.index)].generation = 1
        }
        freeList.append(entity.index)
        liveEntityCount -= 1
    }

    public func isAlive(_ entity: Entity) -> Bool {
        guard entity.index < records.count else { return false }
        let record = records[Int(entity.index)]
        return record.alive && record.generation == entity.generation
    }

    public func contains<T: Component>(_ entity: Entity, _ type: T.Type = T.self) -> Bool {
        guard isAlive(entity), let id = registry.id(of: type) else { return false }
        let record = records[Int(entity.index)]
        return archetypes[Int(record.archetype)].has(id)
    }

    // MARK: - Components

    public func set<T: TrivialComponent>(_ entity: Entity, _ value: T) {
        _ = registry.register(T.self)
        insert(entity, value)
    }

    public func set<T: Component>(_ entity: Entity, _ value: T) {
        _ = registry.register(T.self)
        insert(entity, value)
    }

    public func get<T: Component>(_ entity: Entity, _ type: T.Type = T.self) -> T? {
        guard isAlive(entity) else { return nil }
        guard let id = registry.id(of: type) else { return nil }
        let record = records[Int(entity.index)]
        let archetype = archetypes[Int(record.archetype)]
        guard let column = archetype.column(of: id), !column.info.isTag else { return nil }
        return column.elementPointer(row: Int(record.row)).assumingMemoryBound(to: T.self).pointee
    }

    public func modify<T: Component>(_ entity: Entity, _ type: T.Type = T.self, _ body: (inout T) -> Void) {
        precondition(!isIterating, "Cannot modify through World while iterating; write query chunks instead")
        guard isAlive(entity), let id = registry.id(of: type) else { return }
        let record = records[Int(entity.index)]
        let archetype = archetypes[Int(record.archetype)]
        guard let column = archetype.column(of: id), !column.info.isTag else { return }
        column.markChanged(tick)
        body(&column.elementPointer(row: Int(record.row)).assumingMemoryBound(to: T.self).pointee)
    }

    public func remove<T: Component>(_ entity: Entity, _ type: T.Type = T.self) {
        precondition(!isIterating, "Cannot remove components while iterating; use Commands")
        guard isAlive(entity), let id = registry.id(of: type) else { return }
        moveEntity(entity, adding: nil, removing: id, value: nil)
    }

    // MARK: - Queries

    public func query() -> QueryBuilder {
        QueryBuilder(world: self)
    }

    public func query<A: Component>(_ a: A.Type) -> Query {
        query().with(a).make()
    }

    public func query<A: Component, B: Component>(_ a: A.Type, _ b: B.Type) -> Query {
        query().with(a).with(b).make()
    }

    public func query<A: Component, B: Component, C: Component>(_ a: A.Type, _ b: B.Type, _ c: C.Type) -> Query {
        query().with(a).with(b).with(c).make()
    }

    public func makeQuery(_ signature: QuerySignature) -> Query {
        Query(world: self, signature: signature)
    }

    func entityCount(matching signature: QuerySignature) -> Int {
        matchingArchetypes(signature).reduce(0) { $0 + archetypes[Int($1)].count }
    }

    func forEachChunk(signature: QuerySignature, _ body: (QueryChunk) -> Void) {
        let ids = matchingArchetypes(signature)
        isIterating = true
        defer { isIterating = false }
        for id in ids {
            let archetype = archetypes[Int(id)]
            guard archetype.count > 0 else { continue }
            if !signature.changed.isEmpty && !chunkChanged(archetype, signature: signature) {
                continue
            }
            body(makeChunk(archetype, range: 0..<archetype.count))
        }
    }

    func forEachChunkParallel(
        signature: QuerySignature,
        jobs: JobSystem,
        _ body: @Sendable (QueryChunk) -> Void
    ) {
        let ids = matchingArchetypes(signature)
        isIterating = true
        defer { isIterating = false }

        var chunks: [QueryChunk] = []
        chunks.reserveCapacity(ids.count)
        for id in ids {
            let archetype = archetypes[Int(id)]
            guard archetype.count > 0 else { continue }
            if !signature.changed.isEmpty && !chunkChanged(archetype, signature: signature) {
                continue
            }
            if archetype.count >= 1024 {
                for range in splitRanges(count: archetype.count, parts: jobs.workerCount) {
                    chunks.append(makeChunk(archetype, range: range))
                }
            } else {
                chunks.append(makeChunk(archetype, range: 0..<archetype.count))
            }
        }

        let snapshot = ChunkList(chunks)
        jobs.parallelFor(iterations: snapshot.chunks.count, minBatch: 1) { index in
            body(snapshot.chunks[index])
        }
    }

    // MARK: - Resources

    public func insertResource<T: Sendable>(_ value: T) {
        resources[ObjectIdentifier(T.self)] = value
    }

    public func resource<T: Sendable>(_ type: T.Type = T.self) -> T? {
        resources[ObjectIdentifier(type)] as? T
    }

    public func modifyResource<T: Sendable>(_ type: T.Type = T.self, _ body: (inout T) -> Void) {
        guard var value = resources[ObjectIdentifier(type)] as? T else { return }
        body(&value)
        resources[ObjectIdentifier(type)] = value
    }

    public func commands() -> Commands {
        Commands(world: self)
    }

    // MARK: - Internals

    func ensureID<T: Component>(_ type: T.Type) -> ComponentID {
        if let id = registry.id(of: type) { return id }
        return registry.register(type)
    }

    func makeBlob<T: Component>(_ value: T) -> ComponentBlob {
        let id = registry.id(of: T.self) ?? registry.register(T.self)
        var copy = value
        return withUnsafePointer(to: &copy) { ptr in
            ComponentBlob(id: id, info: registry.info(id), valueSrc: UnsafeRawPointer(ptr))
        }
    }

    func apply(_ ops: [CommandOp]) {
        for op in ops {
            switch op {
            case .spawn(let blobs):
                let entity = create()
                for blob in blobs {
                    insertBlob(entity, blob)
                    blob.destroy()
                }
            case .destroy(let entity):
                destroy(entity)
            case .insert(let entity, let blob):
                if isAlive(entity) {
                    insertBlob(entity, blob)
                }
                blob.destroy()
            case .remove(let entity, let id):
                if isAlive(entity) {
                    moveEntity(entity, adding: nil, removing: id, value: nil)
                }
            }
        }
    }

    private func registerBuiltins() {
        registry.register(Disabled.self)
        registry.register(Parent.self)
        registry.register(Children.self)
        registry.register(Name.self)
    }

    private func insert<T: Component>(_ entity: Entity, _ value: T) {
        precondition(!isIterating, "Cannot insert components while iterating; use Commands")
        precondition(isAlive(entity), "insert on dead entity")
        let id = registry.id(of: T.self) ?? registry.register(T.self)
        var copy = value
        withUnsafePointer(to: &copy) { ptr in
            moveEntity(entity, adding: id, removing: nil, value: UnsafeRawPointer(ptr))
        }
    }

    private func insertBlob(_ entity: Entity, _ blob: ComponentBlob) {
        moveEntity(entity, adding: blob.id, removing: nil, value: UnsafeRawPointer(blob.storage))
    }

    private func moveEntity(
        _ entity: Entity,
        adding: ComponentID?,
        removing: ComponentID?,
        value: UnsafeRawPointer?
    ) {
        let record = records[Int(entity.index)]
        let source = archetypes[Int(record.archetype)]
        let sourceRow = Int(record.row)

        if let adding, source.has(adding) {
            if let value, let column = source.column(of: adding), !column.info.isTag {
                column.info.deinitialize(column.elementPointer(row: sourceRow), 1)
                column.info.copyInitialize(column.elementPointer(row: sourceRow), value)
                column.markChanged(tick)
            }
            return
        }
        if let removing, !source.has(removing) {
            return
        }

        var nextSignature = source.signature
        if let adding { nextSignature.insert(adding.index) }
        if let removing { nextSignature.remove(removing.index) }

        let destination = archetypes[Int(ensureArchetype(nextSignature))]
        let destRow = destination.appendUninitialized(entity)

        for componentID in destination.componentIDs {
            if let adding, componentID == adding, let value {
                destination.initializeComponent(id: componentID, row: destRow, from: value, tick: tick)
            } else {
                destination.moveComponent(
                    id: componentID,
                    fromRow: sourceRow,
                    from: source,
                    toRow: destRow,
                    tick: tick
                )
            }
        }

        if let removing {
            source.deinitializeComponent(id: removing, row: sourceRow)
        }

        let moved = source.swapRemoveUninitialized(sourceRow)
        if let moved {
            records[Int(moved.index)].row = UInt32(sourceRow)
        }

        records[Int(entity.index)].archetype = destination.id
        records[Int(entity.index)].row = UInt32(destRow)
    }

    @discardableResult
    private func ensureArchetype(_ signature: BitSet512) -> UInt32 {
        if let existing = archetypeBySignature[signature] {
            return existing
        }
        let id = UInt32(archetypes.count)
        let archetype = Archetype(id: id, signature: signature, registry: registry)
        archetypes.append(archetype)
        archetypeBySignature[signature] = id
        queryCache.removeAll(keepingCapacity: true)
        return id
    }

    func matchingArchetypes(_ signature: QuerySignature) -> [UInt32] {
        if let cached = queryCache[signature] {
            return cached
        }
        var matches: [UInt32] = []
        for archetype in archetypes where signature.matches(archetype.signature) {
            matches.append(archetype.id)
        }
        queryCache[signature] = matches
        return matches
    }

    private func makeChunk(_ archetype: Archetype, range: Range<Int>) -> QueryChunk {
        QueryChunk(
            archetypeID: archetype.id,
            entities: UnsafeBufferPointer(
                start: UnsafePointer(archetype.entityPointer.advanced(by: range.lowerBound)),
                count: range.count
            ),
            count: range.count,
            rowOffset: range.lowerBound,
            archetype: archetype,
            registry: registry,
            tick: tick
        )
    }

    private func chunkChanged(_ archetype: Archetype, signature: QuerySignature) -> Bool {
        for index in signature.changed.indices {
            let id = ComponentID(rawValue: UInt16(index))
            if let column = archetype.column(of: id),
               column.lastChangeTick == tick || column.lastChangeTick == tick &- 1
            {
                return true
            }
        }
        return false
    }

    private final class ChunkList: @unchecked Sendable {
        let chunks: [QueryChunk]
        init(_ chunks: [QueryChunk]) { self.chunks = chunks }
    }

    private func splitRanges(count: Int, parts: Int) -> [Range<Int>] {
        let n = max(1, min(parts, count))
        let size = (count + n - 1) / n
        var ranges: [Range<Int>] = []
        var start = 0
        while start < count {
            let end = min(start + size, count)
            ranges.append(start..<end)
            start = end
        }
        return ranges
    }
}
