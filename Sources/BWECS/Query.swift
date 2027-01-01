import BWCore
import BWJobs

public struct QuerySignature: Hashable, Sendable {
    public var required: BitSet512
    public var optional: BitSet512
    public var excluded: BitSet512
    public var changed: BitSet512

    public init(
        required: BitSet512 = BitSet512(),
        optional: BitSet512 = BitSet512(),
        excluded: BitSet512 = BitSet512(),
        changed: BitSet512 = BitSet512()
    ) {
        self.required = required
        self.optional = optional
        self.excluded = excluded
        self.changed = changed
    }

    public func matches(_ signature: BitSet512) -> Bool {
        signature.isSuperset(of: required) && signature.isDisjoint(with: excluded)
    }
}

/// Contiguous SoA slice for one archetype. This is the 120 Hz iteration path.
public struct QueryChunk: @unchecked Sendable {
    public let archetypeID: UInt32
    public let entities: UnsafeBufferPointer<Entity>
    public let count: Int
    public let rowOffset: Int
    let archetype: Archetype
    let registry: ComponentRegistry
    let tick: UInt32

    public func read<T: Component>(_ type: T.Type = T.self) -> UnsafeBufferPointer<T> {
        guard let id = registry.id(of: type),
              let column = archetype.column(of: id),
              !column.info.isTag
        else {
            return UnsafeBufferPointer(start: nil, count: 0)
        }
        let ptr = column.pointer.bindMemory(to: T.self, capacity: max(archetype.count, 1))
            .advanced(by: rowOffset)
        return UnsafeBufferPointer(start: UnsafePointer(ptr), count: count)
    }

    public func write<T: Component>(_ type: T.Type = T.self) -> UnsafeMutableBufferPointer<T> {
        guard let id = registry.id(of: type),
              let column = archetype.column(of: id),
              !column.info.isTag
        else {
            return UnsafeMutableBufferPointer(start: nil, count: 0)
        }
        column.markChanged(tick)
        let ptr = column.pointer.bindMemory(to: T.self, capacity: max(archetype.count, 1))
            .advanced(by: rowOffset)
        return UnsafeMutableBufferPointer(start: ptr, count: count)
    }

    public func has<T: Component>(_ type: T.Type = T.self) -> Bool {
        guard let id = registry.id(of: type) else { return false }
        return archetype.has(id)
    }

    public func changed<T: Component>(_ type: T.Type = T.self) -> Bool {
        guard let id = registry.id(of: type),
              let column = archetype.column(of: id)
        else { return false }
        return column.lastChangeTick == tick || column.lastChangeTick == tick &- 1
    }
}

public struct Query: @unchecked Sendable {
    unowned let world: World
    public let signature: QuerySignature

    public var entityCount: Int {
        world.entityCount(matching: signature)
    }

    public func chunks(_ body: (QueryChunk) -> Void) {
        world.forEachChunk(signature: signature, body)
    }

    public func parallelChunks(jobs: JobSystem = .shared, _ body: @Sendable (QueryChunk) -> Void) {
        world.forEachChunkParallel(signature: signature, jobs: jobs, body)
    }

    public func forEach(_ body: (Entity) -> Void) {
        chunks { chunk in
            for i in 0..<chunk.count {
                body(chunk.entities[i])
            }
        }
    }

    public func forEach<A: Component>(_ a: A.Type, _ body: (Entity, inout A) -> Void) {
        chunks { chunk in
            let components = chunk.write(A.self)
            for i in 0..<chunk.count {
                body(chunk.entities[i], &components[i])
            }
        }
    }

    public func forEach<A: Component, B: Component>(
        _ a: A.Type,
        _ b: B.Type,
        _ body: (Entity, inout A, inout B) -> Void
    ) {
        chunks { chunk in
            let ca = chunk.write(A.self)
            let cb = chunk.write(B.self)
            for i in 0..<chunk.count {
                body(chunk.entities[i], &ca[i], &cb[i])
            }
        }
    }
}

public struct QueryBuilder {
    unowned let world: World
    var signature = QuerySignature()

    public func with<T: Component>(_ type: T.Type) -> QueryBuilder {
        var copy = self
        copy.signature.required.insert(world.ensureID(type).index)
        return copy
    }

    public func withOptional<T: Component>(_ type: T.Type) -> QueryBuilder {
        var copy = self
        copy.signature.optional.insert(world.ensureID(type).index)
        return copy
    }

    public func without<T: Component>(_ type: T.Type) -> QueryBuilder {
        var copy = self
        copy.signature.excluded.insert(world.ensureID(type).index)
        return copy
    }

    public func changed<T: Component>(_ type: T.Type) -> QueryBuilder {
        var copy = self
        let index = world.ensureID(type).index
        copy.signature.changed.insert(index)
        copy.signature.required.insert(index)
        return copy
    }

    public func make() -> Query {
        world.makeQuery(signature)
    }
}
