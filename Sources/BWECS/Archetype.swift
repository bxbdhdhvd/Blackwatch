import BWCore

final class Column: @unchecked Sendable {
    let info: ComponentInfo
    private(set) var pointer: UnsafeMutableRawPointer
    private(set) var capacity: Int
    var lastChangeTick: UInt32 = 0

    init(info: ComponentInfo, capacity: Int) {
        self.info = info
        self.capacity = max(capacity, 16)
        if info.isTag {
            self.pointer = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)
        } else {
            self.pointer = UnsafeMutableRawPointer.allocate(
                byteCount: self.capacity * info.stride,
                alignment: max(info.alignment, 1)
            )
        }
    }

    deinit {
        pointer.deallocate()
    }

    func reserve(_ newCapacity: Int, count: Int) {
        guard !info.isTag, newCapacity > capacity else { return }
        var grown = capacity
        while grown < newCapacity { grown *= 2 }
        let next = UnsafeMutableRawPointer.allocate(
            byteCount: grown * info.stride,
            alignment: max(info.alignment, 1)
        )
        if count > 0 {
            info.moveInitialize(next, pointer, count)
        }
        pointer.deallocate()
        pointer = next
        capacity = grown
    }

    func elementPointer(row: Int) -> UnsafeMutableRawPointer {
        pointer.advanced(by: row * info.stride)
    }

    func markChanged(_ tick: UInt32) {
        lastChangeTick = tick
    }
}

final class Archetype: @unchecked Sendable {
    let id: UInt32
    let signature: BitSet512
    let componentIDs: [ComponentID]
    private let columnsByID: [Int: Int]
    private(set) var columns: [Column]
    private(set) var entityPointer: UnsafeMutablePointer<Entity>
    private(set) var entityCapacity: Int
    private(set) var count: Int = 0
    var addEdges: [UInt16: UInt32] = [:]
    var removeEdges: [UInt16: UInt32] = [:]

    init(id: UInt32, signature: BitSet512, registry: ComponentRegistry, capacity: Int = 16) {
        self.id = id
        self.signature = signature
        self.componentIDs = signature.indices.map { ComponentID(rawValue: UInt16($0)) }
        var map: [Int: Int] = [:]
        var cols: [Column] = []
        cols.reserveCapacity(componentIDs.count)
        for (offset, componentID) in componentIDs.enumerated() {
            map[componentID.index] = offset
            cols.append(Column(info: registry.info(componentID), capacity: capacity))
        }
        self.columnsByID = map
        self.columns = cols
        self.entityCapacity = max(capacity, 16)
        self.entityPointer = UnsafeMutablePointer<Entity>.allocate(capacity: self.entityCapacity)
    }

    deinit {
        for column in columns where !column.info.isTag {
            column.info.deinitialize(column.pointer, count)
        }
        entityPointer.deallocate()
    }

    func entity(at row: Int) -> Entity {
        entityPointer[row]
    }

    func columnIndex(of id: ComponentID) -> Int? {
        columnsByID[id.index]
    }

    func column(of id: ComponentID) -> Column? {
        guard let index = columnsByID[id.index] else { return nil }
        return columns[index]
    }

    func has(_ id: ComponentID) -> Bool {
        signature.contains(id.index)
    }

    func reserve(_ capacity: Int) {
        if capacity > entityCapacity {
            var grown = entityCapacity
            while grown < capacity { grown *= 2 }
            let next = UnsafeMutablePointer<Entity>.allocate(capacity: grown)
            if count > 0 {
                next.initialize(from: entityPointer, count: count)
                entityPointer.deinitialize(count: count)
            }
            entityPointer.deallocate()
            entityPointer = next
            entityCapacity = grown
        }
        for column in columns {
            column.reserve(capacity, count: count)
        }
    }

    /// Appends an entity and leaves component slots uninitialized. Caller must initialize them.
    @discardableResult
    func appendUninitialized(_ entity: Entity) -> Int {
        let row = count
        reserve(row + 1)
        entityPointer.advanced(by: row).initialize(to: entity)
        count += 1
        return row
    }

    func initializeComponent(id: ComponentID, row: Int, from src: UnsafeRawPointer, tick: UInt32) {
        guard let column = column(of: id) else { return }
        if !column.info.isTag {
            column.info.copyInitialize(column.elementPointer(row: row), src)
        }
        column.markChanged(tick)
    }

    func moveComponent(id: ComponentID, fromRow: Int, from source: Archetype, toRow: Int, tick: UInt32) {
        guard let dst = column(of: id), let src = source.column(of: id) else { return }
        if !dst.info.isTag {
            dst.info.moveInitialize(dst.elementPointer(row: toRow), src.elementPointer(row: fromRow), 1)
        }
        dst.markChanged(tick)
        src.markChanged(tick)
    }

    func deinitializeComponent(id: ComponentID, row: Int) {
        guard let column = column(of: id), !column.info.isTag else { return }
        column.info.deinitialize(column.elementPointer(row: row), 1)
    }

    /// Destroys every component on `row`, then swap-removes the row.
    /// Returns the entity that was moved into `row`, if any.
    func destroyRow(_ row: Int, tick: UInt32) -> Entity? {
        precondition(row >= 0 && row < count)
        for column in columns {
            if !column.info.isTag {
                column.info.deinitialize(column.elementPointer(row: row), 1)
            }
            column.markChanged(tick)
        }
        return swapRemoveUninitialized(row)
    }

    /// Swap-removes a row whose components have already been moved or destroyed.
    /// Returns the entity that was moved into `row`, if any.
    func swapRemoveUninitialized(_ row: Int) -> Entity? {
        let last = count - 1
        var moved: Entity?
        if row != last {
            let lastEntity = entityPointer[last]
            for column in columns where !column.info.isTag {
                column.info.moveInitialize(
                    column.elementPointer(row: row),
                    column.elementPointer(row: last),
                    1
                )
            }
            entityPointer[row] = lastEntity
            moved = lastEntity
        }
        entityPointer.advanced(by: last).deinitialize(count: 1)
        count -= 1
        return moved
    }
}
