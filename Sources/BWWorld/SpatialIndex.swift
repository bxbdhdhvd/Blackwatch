import BWMath
import BWECS

/// Cell hash for huge-world neighbor queries. Lookup cost tracks loaded cells, not map size.
public struct SpatialIndex: Sendable {
    public private(set) var cells: [CellCoord: [Entity]] = [:]

    public init() {}

    public mutating func insert(_ entity: Entity, at cell: CellCoord) {
        cells[cell, default: []].append(entity)
    }

    public mutating func remove(_ entity: Entity, at cell: CellCoord) {
        guard var list = cells[cell] else { return }
        list.removeAll { $0 == entity }
        if list.isEmpty {
            cells.removeValue(forKey: cell)
        } else {
            cells[cell] = list
        }
    }

    public mutating func move(_ entity: Entity, from: CellCoord, to: CellCoord) {
        guard from != to else { return }
        remove(entity, at: from)
        insert(entity, at: to)
    }

    public func entities(in cell: CellCoord) -> [Entity] {
        cells[cell] ?? []
    }

    public func entities(around center: CellCoord, radius: Int32) -> [Entity] {
        var result: [Entity] = []
        let r = Int(radius)
        for z in -r...r {
            for y in -r...r {
                for x in -r...r {
                    let cell = CellCoord(
                        x: center.x + Int32(x),
                        y: center.y + Int32(y),
                        z: center.z + Int32(z)
                    )
                    if let list = cells[cell] {
                        result.append(contentsOf: list)
                    }
                }
            }
        }
        return result
    }

    public mutating func rebuild(from world: World) {
        cells.removeAll(keepingCapacity: true)
        world.query(PartitionCoord.self).chunks { chunk in
            let coords = chunk.read(PartitionCoord.self)
            for i in 0..<chunk.count {
                insert(chunk.entities[i], at: coords[i].cell)
            }
        }
    }
}
