/// Generational entity identifier. Indices recycle after destroy; generation rejects stale handles.
public struct Entity: Hashable, Sendable, Comparable, BitwiseCopyable {
    public var index: UInt32
    public var generation: UInt32

    public init(index: UInt32, generation: UInt32) {
        self.index = index
        self.generation = generation
    }

    public static let null = Entity(index: .max, generation: 0)

    public var isNull: Bool { index == .max }

    public static func < (lhs: Entity, rhs: Entity) -> Bool {
        if lhs.index != rhs.index { return lhs.index < rhs.index }
        return lhs.generation < rhs.generation
    }
}

struct EntityRecord {
    var generation: UInt32 = 1
    var archetype: UInt32 = 0
    var row: UInt32 = 0
    var alive: Bool = false
}
