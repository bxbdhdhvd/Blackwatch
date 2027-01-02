import Foundation
import RogueECS

/// Places the camera behind and over the player's shoulder, looking at the avatar.
public struct CameraFollowSystem: System {
    public var back: Float
    public var height: Float
    public var shoulder: Float

    public init(back: Float = 12.5, height: Float = 5.2, shoulder: Float = 1.8) {
        self.back = back
        self.height = height
        self.shoulder = shoulder
    }

    public func update(world: World, deltaTime: Float) {
        var target = Position3()
        var yaw: Float = 0
        var found = false
        world.forEach(Player.self) { entity, _ in
            if let position = world.get(Position3.self, from: entity) {
                target = position
                yaw = world.get(Rotation3.self, from: entity)?.yaw ?? 0
                found = true
            }
        }
        guard found else { return }
        let forwardX = sin(yaw)
        let forwardZ = cos(yaw)
        let rightX = cos(yaw)
        let rightZ = -sin(yaw)
        world.forEachMut(Camera.self, Position3.self) { _, camera, position in
            position.x = target.x - forwardX * self.back + rightX * self.shoulder
            position.y = target.y + self.height
            position.z = target.z - forwardZ * self.back + rightZ * self.shoulder
            camera.lookX = target.x
            camera.lookY = target.y + 2.1
            camera.lookZ = target.z
        }
    }
}
