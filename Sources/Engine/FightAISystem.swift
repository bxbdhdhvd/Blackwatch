import Foundation
import RogueECS

/// Enemies chase the player on the ground plane and face them.
public struct FightAISystem: System {
    public var speed: Float

    public init(speed: Float = 2.8) {
        self.speed = speed
    }

    public func update(world: World, deltaTime: Float) {
        var playerPose = Position3()
        var found = false
        world.forEach(Player.self) { entity, _ in
            if let pose = world.get(Position3.self, from: entity) {
                playerPose = pose
                found = true
            }
        }
        guard found else { return }

        world.forEachMut(Enemy.self, Velocity3.self) { entity, _, velocity in
            guard let pose = world.get(Position3.self, from: entity) else { return }
            let dx = playerPose.x - pose.x
            let dz = playerPose.z - pose.z
            let dist = sqrt(dx * dx + dz * dz)
            if dist > 1.6 {
                velocity.dx = (dx / dist) * self.speed
                velocity.dz = (dz / dist) * self.speed
            } else {
                velocity.dx *= 0.4
                velocity.dz *= 0.4
            }
            if dist > 0.05 {
                world.set(Rotation3(yaw: atan2(dx, dz)), on: entity)
            }
        }
    }
}
