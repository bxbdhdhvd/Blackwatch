import RogueECS

/// Places every camera behind and above the player, looking at the player pose.
public struct CameraFollowSystem: System {
    public var back: Float
    public var height: Float

    public init(back: Float = 8.5, height: Float = 4.2) {
        self.back = back
        self.height = height
    }

    public func update(world: World, deltaTime: Float) {
        var target = Position3()
        var found = false
        world.forEach(Player.self) { entity, _ in
            if let position = world.get(Position3.self, from: entity) {
                target = position
                found = true
            }
        }
        guard found else { return }
        world.forEachMut(Camera.self, Position3.self) { _, camera, position in
            position.x = target.x
            position.y = target.y + self.height
            position.z = target.z - self.back
            camera.lookX = target.x
            camera.lookY = target.y
            camera.lookZ = target.z
        }
    }
}
