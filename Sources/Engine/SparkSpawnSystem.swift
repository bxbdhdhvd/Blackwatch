import Foundation
import RogueECS

/// Keeps a handful of short-lived sparks around the player so expiry and spawn stay visible.
public final class SparkSpawnSystem: System {
    public var textureId: UInt32
    public var targetCount: Int
    public var player: Entity
    private var serial: Int = 0

    public init(textureId: UInt32, targetCount: Int, player: Entity) {
        self.textureId = textureId
        self.targetCount = targetCount
        self.player = player
    }

    public func update(world: World, deltaTime: Float) {
        var live = 0
        world.forEach(Spark.self) { _, _ in
            live += 1
        }
        guard live < targetCount else { return }
        guard let origin = world.get(Position.self, from: player) else { return }

        let missing = targetCount - live
        for _ in 0..<missing {
            serial += 1
            let entity = world.spawn(name: "spark-\(serial)")
            let angle = Float(serial) * 1.7
            let radius = 1.4 + Float(serial % 5) * 0.35
            world.add(
                Position(
                    x: origin.x + cos(angle) * radius,
                    y: origin.y + sin(angle) * radius
                ),
                to: entity
            )
            world.add(Velocity(dx: cos(angle + 1.2) * 1.6, dy: sin(angle + 1.2) * 1.6), to: entity)
            world.add(Sprite(textureId: textureId, width: 0.28, height: 0.28), to: entity)
            world.add(Lifetime(remaining: 1.6 + Float(serial % 4) * 0.35), to: entity)
            world.add(Spark(), to: entity)
        }
    }
}
