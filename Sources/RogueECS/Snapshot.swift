import Foundation

/// Binary snapshot of living entities and the gameplay components on them.
/// Used to measure serialized size; restore is not required for the bench.
public enum WorldSnapshot {
    public static let magic: UInt32 = 0x524F4755 // "ROGU"

    public static func serialize(_ world: World) -> Data {
        var data = Data()
        data.reserveCapacity(world.entityCount * 96)

        append(magic, to: &data)
        append(UInt32(world.entityCount), to: &data)

        world.forEachEntity { entity in
            append(entity.index, to: &data)
            append(entity.version, to: &data)
            append(entity.name, to: &data)
            append(world.get(Position.self, from: entity), to: &data)
            append(world.get(Velocity.self, from: entity), to: &data)
            append(world.get(Health.self, from: entity), to: &data)
            append(world.get(AI.self, from: entity), to: &data)
            append(world.get(Physics.self, from: entity), to: &data)
            append(world.get(Lifetime.self, from: entity), to: &data)
        }
        return data
    }

    private static func append(_ value: UInt32, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func append(_ value: String, to data: inout Data) {
        let utf8 = Array(value.utf8)
        append(UInt32(utf8.count), to: &data)
        data.append(contentsOf: utf8)
    }

    private static func append(_ value: Float, to data: inout Data) {
        var bits = value.bitPattern.littleEndian
        withUnsafeBytes(of: &bits) { data.append(contentsOf: $0) }
    }

    private static func append(_ position: Position?, to data: inout Data) {
        data.append(position == nil ? 0 : 1)
        if let position {
            append(position.x, to: &data)
            append(position.y, to: &data)
        }
    }

    private static func append(_ velocity: Velocity?, to data: inout Data) {
        data.append(velocity == nil ? 0 : 1)
        if let velocity {
            append(velocity.dx, to: &data)
            append(velocity.dy, to: &data)
        }
    }

    private static func append(_ health: Health?, to data: inout Data) {
        data.append(health == nil ? 0 : 1)
        if let health {
            append(health.current, to: &data)
            append(health.maximum, to: &data)
            append(health.regenPerSecond, to: &data)
        }
    }

    private static func append(_ ai: AI?, to data: inout Data) {
        data.append(ai == nil ? 0 : 1)
        if let ai {
            data.append(ai.state)
            append(ai.targetX, to: &data)
            append(ai.targetY, to: &data)
            append(ai.thinkTimer, to: &data)
        }
    }

    private static func append(_ physics: Physics?, to data: inout Data) {
        data.append(physics == nil ? 0 : 1)
        if let physics {
            append(physics.ax, to: &data)
            append(physics.ay, to: &data)
            append(physics.drag, to: &data)
        }
    }

    private static func append(_ lifetime: Lifetime?, to data: inout Data) {
        data.append(lifetime == nil ? 0 : 1)
        if let lifetime {
            append(lifetime.remaining, to: &data)
        }
    }
}
