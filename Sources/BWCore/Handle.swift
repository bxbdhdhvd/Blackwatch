/// Generational handle used by GPU resources, assets, and other pooled objects.
public struct Handle<Tag>: Hashable, Sendable {
    public var index: UInt32
    public var generation: UInt32

    public init(index: UInt32, generation: UInt32) {
        self.index = index
        self.generation = generation
    }

    public static var null: Handle<Tag> {
        Handle(index: .max, generation: 0)
    }

    public var isNull: Bool { index == .max }
}
