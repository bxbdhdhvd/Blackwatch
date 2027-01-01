public final class MovementSystem: System {
    public init() {}

    public func update(scene: Scene, deltaTime: Float) {
        for entity in scene.entities {
            guard let velocity = scene.get(VelocityComponent.self, for: entity) else {
                continue
            }

            scene.update(PositionComponent.self, for: entity) { position in
                position.x += velocity.dx * deltaTime
                position.y += velocity.dy * deltaTime
            }
        }
    }
}