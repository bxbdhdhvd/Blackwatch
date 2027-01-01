import Foundation

/// Common binary snapshot so disk size reflects scene content, while serialize
/// time reflects how each backend walks its storage.
public enum SceneSnapshot {
    public static let magic: UInt32 = 0x42574543 // BWEC
    public static let version: UInt32 = 1

    public static func serialize<W: WorldBackend>(_ world: W) -> Data {
        SceneComponents.registerAll()
        var data = Data()
        data.reserveCapacity(64 + world.entityCount * 96)
        append(magic, to: &data)
        append(version, to: &data)
        append(UInt32(world.entityCount), to: &data)

        world.forEachEntity { entity in
            append(entity.index, to: &data)
            append(entity.generation, to: &data)
            var mask: UInt64 = 0
            if world.has(Transform.self, entity: entity) { mask |= componentBit(Transform.self) }
            if world.has(Velocity.self, entity: entity) { mask |= componentBit(Velocity.self) }
            if world.has(Health.self, entity: entity) { mask |= componentBit(Health.self) }
            if world.has(Team.self, entity: entity) { mask |= componentBit(Team.self) }
            if world.has(Renderable.self, entity: entity) { mask |= componentBit(Renderable.self) }
            if world.has(AIState.self, entity: entity) { mask |= componentBit(AIState.self) }
            if world.has(PhysicsBody.self, entity: entity) { mask |= componentBit(PhysicsBody.self) }
            if world.has(Lifetime.self, entity: entity) { mask |= componentBit(Lifetime.self) }
            append(mask, to: &data)
            if mask & componentBit(Transform.self) != 0, let c = world.get(Transform.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(Velocity.self) != 0, let c = world.get(Velocity.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(Health.self) != 0, let c = world.get(Health.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(Team.self) != 0, let c = world.get(Team.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(Renderable.self) != 0, let c = world.get(Renderable.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(AIState.self) != 0, let c = world.get(AIState.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(PhysicsBody.self) != 0, let c = world.get(PhysicsBody.self, from: entity) { append(c, to: &data) }
            if mask & componentBit(Lifetime.self) != 0, let c = world.get(Lifetime.self, from: entity) { append(c, to: &data) }
        }
        return data
    }

    public static func deserialize<W: WorldBackend>(_ data: Data, into world: W) {
        SceneComponents.registerAll()
        world.clear()
        data.withUnsafeBytes { raw in
            var offset = 0
            let magicValue: UInt32 = read(raw, offset: &offset)
            let versionValue: UInt32 = read(raw, offset: &offset)
            precondition(magicValue == magic && versionValue == version, "invalid snapshot")
            let count: UInt32 = read(raw, offset: &offset)
            for _ in 0..<count {
                let index: UInt32 = read(raw, offset: &offset)
                let generation: UInt32 = read(raw, offset: &offset)
                let mask: UInt64 = read(raw, offset: &offset)
                let entity = world.restoreEntity(index: index, generation: generation)
                if mask & componentBit(Transform.self) != 0 {
                    let c: Transform = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(Velocity.self) != 0 {
                    let c: Velocity = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(Health.self) != 0 {
                    let c: Health = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(Team.self) != 0 {
                    let c: Team = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(Renderable.self) != 0 {
                    let c: Renderable = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(AIState.self) != 0 {
                    let c: AIState = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(PhysicsBody.self) != 0 {
                    let c: PhysicsBody = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
                if mask & componentBit(Lifetime.self) != 0 {
                    let c: Lifetime = read(raw, offset: &offset)
                    world.add(c, to: entity)
                }
            }
            world.endRestore()
        }
    }

    private static func append<T>(_ value: T, to data: inout Data) {
        var value = value
        withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
    }

    private static func read<T>(_ raw: UnsafeRawBufferPointer, offset: inout Int) -> T {
        let size = MemoryLayout<T>.size
        let value = raw.loadUnaligned(fromByteOffset: offset, as: T.self)
        offset += size
        return value
    }
}
