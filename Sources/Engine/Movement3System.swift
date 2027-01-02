import RogueECS

/// Adds `Velocity3` to `Position3` for every entity that has both.
public struct Movement3System: System {
    public init() {}

    public func update(world: World, deltaTime: Float) {
        world.forEachMut(Position3.self, Velocity3.self) { _, position, velocity in
            position.x += velocity.dx * deltaTime
            position.y += velocity.dy * deltaTime
            position.z += velocity.dz * deltaTime
        }
        world.forEachMut(Player.self, Position3.self) { _, _, position in
            if position.y < 0.45 {
                position.y = 0.45
            }
        }
    }
}

/// Copies rogue 2D `Position` onto `Position3` so gameplay systems stay on the ground plane.
/// `Position.x` maps to `Position3.x`. `Position.y` maps to `Position3.z`.
public struct PoseBridgeSystem: System {
    public init() {}

    public func update(world: World, deltaTime: Float) {
        world.forEachMut(Position.self, Position3.self) { entity, position, pose in
            if world.has(Player.self, on: entity) { return }
            pose.x = position.x
            pose.z = position.y
        }
        world.forEachMut(Spark.self, Rotation3.self) { _, _, rotation in
            rotation.yaw += 1.8 * deltaTime
            rotation.pitch += 1.1 * deltaTime
        }
    }
}
