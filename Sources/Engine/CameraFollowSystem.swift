import RogueECS

/// Copies the player `Position` onto every camera entity.
public struct CameraFollowSystem: System {
    public init() {}

    public func update(world: World, deltaTime: Float) {
        var target = Position()
        var found = false
        world.forEach(Player.self) { entity, _ in
            if let position = world.get(Position.self, from: entity) {
                target = position
                found = true
            }
        }
        guard found else { return }
        world.forEachMut(Camera.self, Position.self) { _, _, position in
            position.x = target.x
            position.y = target.y
        }
    }
}
