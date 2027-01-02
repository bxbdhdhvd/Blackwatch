public struct ClassMovementSystem: ClassSystem {
    public init() {}

    public func update(world: ClassWorld, deltaTime: Float) {
        world.forEachMut(Position.self, Velocity.self) { _, position, velocity in
            position.x += velocity.dx * deltaTime
            position.y += velocity.dy * deltaTime
        }
    }
}

public struct ClassHealthSystem: ClassSystem {
    public init() {}

    public func update(world: ClassWorld, deltaTime: Float) {
        world.forEachMut(Health.self) { _, health in
            health.current += health.regenPerSecond * deltaTime
            health.current -= 0.25 * deltaTime
            if health.current > health.maximum {
                health.current = health.maximum
            }
            if health.current < 0 {
                health.current = 0
            }
        }
    }
}

public struct ClassAISystem: ClassSystem {
    public init() {}

    public func update(world: ClassWorld, deltaTime: Float) {
        world.forEachMut(AI.self, Velocity.self, Position.self) { _, ai, velocity, position in
            ai.thinkTimer -= deltaTime
            if ai.thinkTimer <= 0 {
                ai.state = ai.state &+ 1
                ai.thinkTimer = 1
                ai.targetX = position.x + Float(ai.state % 7) - 3
                ai.targetY = position.y + Float(ai.state % 5) - 2
            }
            let steer: Float = 0.5 * deltaTime
            velocity.dx += (ai.targetX - position.x) * steer
            velocity.dy += (ai.targetY - position.y) * steer
        }
    }
}

public struct ClassPhysicsSystem: ClassSystem {
    public init() {}

    public func update(world: ClassWorld, deltaTime: Float) {
        world.forEachMut(Physics.self, Velocity.self) { _, physics, velocity in
            velocity.dx += physics.ax * deltaTime
            velocity.dy += physics.ay * deltaTime
            let damp = 1 - physics.drag * deltaTime
            velocity.dx *= damp
            velocity.dy *= damp
        }
    }
}

public struct ClassLifetimeCountdownSystem: ClassSystem {
    public init() {}

    public func update(world: ClassWorld, deltaTime: Float) {
        world.forEachMut(Lifetime.self) { _, lifetime in
            lifetime.remaining -= deltaTime
        }
    }
}

public struct ClassLifetimeExpirySystem: ClassSystem {
    public init() {}

    public func update(world: ClassWorld, deltaTime: Float) {
        var expired: [Entity] = []
        world.forEach(Lifetime.self) { entity, lifetime in
            if lifetime.remaining <= 0 {
                expired.append(entity)
            }
        }
        if !expired.isEmpty {
            world.despawns(expired)
        }
    }
}

public func addGameplaySystems(to world: ClassWorld) {
    world.addSystem(ClassAISystem())
    world.addSystem(ClassPhysicsSystem())
    world.addSystem(ClassMovementSystem())
    world.addSystem(ClassHealthSystem())
    world.addSystem(ClassLifetimeCountdownSystem())
    world.addSystem(ClassLifetimeExpirySystem())
}

@discardableResult
public func spawnSimulatedEntity(
    into world: ClassWorld,
    index: Int,
    lifetime: Float
) -> Entity {
    let name = "e\(index)"
    let entity = world.spawn(name: name)
    let i = Float(index)
    world.add(Position(x: i.truncatingRemainder(dividingBy: 100), y: i.truncatingRemainder(dividingBy: 50)), to: entity)
    world.add(Velocity(dx: 1 + (i.truncatingRemainder(dividingBy: 3)), dy: 0.5), to: entity)
    world.add(Health(current: 80, maximum: 100, regenPerSecond: 5), to: entity)
    world.add(AI(state: UInt8(index % 4), targetX: 10, targetY: 4, thinkTimer: 0.5), to: entity)
    world.add(Physics(ax: 0.1, ay: -9.8, drag: 0.05), to: entity)
    world.add(Lifetime(remaining: lifetime), to: entity)
    return entity
}
