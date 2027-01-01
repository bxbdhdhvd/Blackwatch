import BWCore

/// Simulation data stored on entities. Prefer trivial structs for hot components.
public protocol Component: Sendable {}

/// Components that can be relocated with a raw copy and need no destructor.
public protocol TrivialComponent: Component, BitwiseCopyable {}

public struct ComponentID: Hashable, Sendable, Comparable {
    public var rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    public var index: Int { Int(rawValue) }

    public static func < (lhs: ComponentID, rhs: ComponentID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct ComponentInfo: @unchecked Sendable {
    public let id: ComponentID
    public let name: String
    public let typeID: ObjectIdentifier
    public let size: Int
    public let stride: Int
    public let alignment: Int
    public let isTag: Bool
    public let isTrivial: Bool

    let copyInitialize: @Sendable (UnsafeMutableRawPointer, UnsafeRawPointer) -> Void
    let moveInitialize: @Sendable (UnsafeMutableRawPointer, UnsafeMutableRawPointer, Int) -> Void
    let deinitialize: @Sendable (UnsafeMutableRawPointer, Int) -> Void
}

public final class ComponentRegistry: @unchecked Sendable {
    public private(set) var infos: [ComponentInfo] = []
    private var idsByType: [ObjectIdentifier: ComponentID] = [:]

    public init() {}

    public var count: Int { infos.count }

    public func info(_ id: ComponentID) -> ComponentInfo {
        infos[id.index]
    }

    public func id<T: Component>(of type: T.Type) -> ComponentID? {
        idsByType[ObjectIdentifier(type)]
    }

    @discardableResult
    public func register<T: TrivialComponent>(_ type: T.Type = T.self) -> ComponentID {
        register(type, trivial: true)
    }

    @discardableResult
    public func register<T: Component>(_ type: T.Type = T.self) -> ComponentID {
        register(type, trivial: false)
    }

    @discardableResult
    private func register<T: Component>(_ type: T.Type, trivial: Bool) -> ComponentID {
        let key = ObjectIdentifier(type)
        if let existing = idsByType[key] {
            return existing
        }
        precondition(infos.count < BitSet512.capacity, "Blackwatch ECS supports at most \(BitSet512.capacity) component types")

        let id = ComponentID(rawValue: UInt16(infos.count))
        let size = MemoryLayout<T>.size
        let stride = max(MemoryLayout<T>.stride, 1)
        let alignment = max(MemoryLayout<T>.alignment, 1)
        let isTag = size == 0

        let info = ComponentInfo(
            id: id,
            name: String(describing: type),
            typeID: key,
            size: size,
            stride: stride,
            alignment: alignment,
            isTag: isTag,
            isTrivial: trivial || isTag,
            copyInitialize: { dst, src in
                if isTag { return }
                if trivial {
                    dst.copyMemory(from: src, byteCount: size)
                } else {
                    dst.initializeMemory(
                        as: T.self,
                        from: src.assumingMemoryBound(to: T.self),
                        count: 1
                    )
                }
            },
            moveInitialize: { dst, src, count in
                if isTag || count == 0 { return }
                if trivial {
                    dst.copyMemory(from: src, byteCount: count * stride)
                } else {
                    dst.assumingMemoryBound(to: T.self).moveInitialize(
                        from: src.assumingMemoryBound(to: T.self),
                        count: count
                    )
                }
            },
            deinitialize: { ptr, count in
                if isTag || trivial || count == 0 { return }
                ptr.assumingMemoryBound(to: T.self).deinitialize(count: count)
            }
        )

        infos.append(info)
        idsByType[key] = id
        return id
    }
}
