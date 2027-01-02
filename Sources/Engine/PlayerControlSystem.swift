import RogueECS

/// Writes player `Velocity` from the current WASD snapshot.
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
        world.forEachMut(Player.self, Velocity.self) { _, _, velocity in
            velocity.dx = axisX * self.speed
            velocity.dy = axisY * self.speed
        }
    }
}
