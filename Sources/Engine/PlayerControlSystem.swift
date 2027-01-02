import Foundation
import RogueECS

/// Writes player `Velocity3` from WASD and queues a jump from Space.
public final class PlayerControlSystem: System {
    public let input: Input
    public let speed: Float

    public init(input: Input, speed: Float) {
        self.input = input
        self.speed = speed
    }

    public func update(world: World, deltaTime: Float) {
        let axisX = input.axisX
        let axisZ = input.axisZ
        let jumpPressed = input.jumpPressed
        let speed = self.speed
        world.forEachMut(Player.self, Velocity3.self) { entity, _, velocity in
            var yaw = world.get(Rotation3.self, from: entity)?.yaw ?? 0
            if axisX != 0 || axisZ != 0 {
                yaw = atan2(axisX, axisZ)
                if var rotation = world.get(Rotation3.self, from: entity) {
                    rotation.yaw = yaw
                    world.set(rotation, on: entity)
                }
            }
            let forwardX = sin(yaw)
            let forwardZ = cos(yaw)
            let rightX = cos(yaw)
            let rightZ = -sin(yaw)
            let moving = axisX != 0 || axisZ != 0
            if moving {
                velocity.dx = (rightX * axisX + forwardX * axisZ) * speed
                velocity.dz = (rightZ * axisX + forwardZ * axisZ) * speed
            } else {
                velocity.dx = 0
                velocity.dz = 0
            }
        }
        if jumpPressed {
            world.forEachMut(Player.self, Locomotion.self) { _, _, locomotion in
                locomotion.jumpQueued = true
            }
        }
    }
}
