/// A handle to one living thing in the `World`.
///
/// `index` picks a slot in the world's entity table. `version` is the
/// generation of that slot. After `despawn`, the world bumps the version,
/// so an old handle with the previous version is rejected. `name` is a
/// label stored with the entity; identity is `index` plus `version`.
public struct Entity: Sendable, Equatable, Hashable {
    public let index: UInt32
    public var name: String
    public let version: UInt32

    public init(index: UInt32, name: String, version: UInt32) {
        self.index = index
        self.name = name
        self.version = version
    }

    /// Two handles name the same living entity when the slot and generation match.
    /// The label is not part of identity.
    public static func == (lhs: Entity, rhs: Entity) -> Bool {
        lhs.index == rhs.index && lhs.version == rhs.version
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(index)
        hasher.combine(version)
    }
}
