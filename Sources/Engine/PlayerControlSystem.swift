import Foundation
import RogueECS

/// Writes player `Velocity3` from the current keyboard snapshot.
/// WASD moves on the ground plane. Space / Q rise. Shift / E drop.
public final class PlayerControlSystem: System {
    public let input: Input
    public let speed: Float

    public init(input: Input, speed: Float) {
        self.input = input
        self.speed = speed
    }

    public func update(world: World, deltaTime: Float) {
        let axisX = input.axisX
        let axisY = input.axisY
        let axisZ = input.axisZ
        let speed = self.speed
        world.forEachMut(Player.self, Velocity3.self) { _, _, velocity in
            velocity.dx = axisX * speed
            velocity.dy = axisY * speed
            velocity.dz = axisZ * speed
        }
        world.forEachMut(Player.self, Rotation3.self) { _, _, rotation in
            if axisX != 0 || axisZ != 0 {
                rotation.yaw = atan2(axisX, axisZ)
            }
        }
    }
}
