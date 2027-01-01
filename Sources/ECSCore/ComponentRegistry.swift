/// Assigns a dense integer id (0..<64) to each component type the process sees.
public final class ComponentRegistry: @unchecked Sendable {
    public static let shared = ComponentRegistry()

    private var nextId: Int = 0
    private var ids: [ObjectIdentifier: Int] = [:]

    public init() {}

    @inline(__always)
    public func id<C: Component>(of type: C.Type) -> Int {
        let key = ObjectIdentifier(type)
        if let existing = ids[key] {
            return existing
        }
        let assigned = nextId
        precondition(assigned < 64, "Blackwatch ECS supports at most 64 component types")
        nextId += 1
        ids[key] = assigned
        return assigned
    }

    @inline(__always)
    public func bit<C: Component>(of type: C.Type) -> UInt64 {
        1 &<< UInt64(id(of: type))
    }
}

@inline(__always)
public func componentBit<C: Component>(_ type: C.Type) -> UInt64 {
    ComponentRegistry.shared.bit(of: type)
}

@inline(__always)
public func componentId<C: Component>(_ type: C.Type) -> Int {
    ComponentRegistry.shared.id(of: type)
}
