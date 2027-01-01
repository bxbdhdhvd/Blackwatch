public struct SceneConfig: Sendable {
    public var entityCount: Int
    public var seed: UInt64

    public init(entityCount: Int, seed: UInt64 = 0xC0FFEE) {
        self.entityCount = entityCount
        self.seed = seed
    }
}

public enum EntityRole: UInt8, Sendable {
    case staticProp = 0
    case npc = 1
    case projectile = 2
    case debris = 3
    case logic = 4

    public static func role(forEntityIndex index: Int) -> EntityRole {
        switch index % 100 {
        case 0..<40: return .staticProp
        case 40..<65: return .npc
        case 65..<80: return .projectile
        case 80..<90: return .debris
        default: return .logic
        }
    }
}

/// Builds a mixed gameplay scene: props, NPCs, projectiles, debris, and logic entities.
public enum SceneBuilder {
    public static func spawn<W: WorldBackend>(into world: W, config: SceneConfig) -> [Entity] {
        SceneComponents.registerAll()
        var rng = SceneRNG(seed: config.seed)
        var entities: [Entity] = []
        entities.reserveCapacity(config.entityCount)

        for i in 0..<config.entityCount {
            let entity = world.createEntity()
            entities.append(entity)
            attach(role: EntityRole.role(forEntityIndex: i), index: i, entity: entity, world: world, rng: &rng)
        }
        return entities
    }

    public static func attach<W: WorldBackend>(
        role: EntityRole,
        index: Int,
        entity: Entity,
        world: W,
        rng: inout SceneRNG
    ) {
        let transform = Transform(
            px: rng.nextFloat(in: -500...500),
            py: rng.nextFloat(in: 0...80),
            pz: rng.nextFloat(in: -500...500),
            qx: 0, qy: rng.nextFloat(in: -1...1), qz: 0, qw: 1,
            sx: 1, sy: 1, sz: 1
        )
        world.add(transform, to: entity)

        switch role {
        case .staticProp:
            world.add(
                Renderable(
                    meshId: rng.nextUInt32() % 64,
                    materialId: rng.nextUInt32() % 32,
                    flags: 1,
                    lod: 0,
                    boundsRadius: rng.nextFloat(in: 0.5...4)
                ),
                to: entity
            )
        case .npc:
            world.add(
                Velocity(
                    vx: rng.nextFloat(in: -3...3),
                    vy: 0,
                    vz: rng.nextFloat(in: -3...3)
                ),
                to: entity
            )
            world.add(Health(current: 100, max: 100, regen: 1), to: entity)
            world.add(Team(id: UInt16(index % 4), flags: 0), to: entity)
            world.add(
                Renderable(meshId: 100 + rng.nextUInt32() % 16, materialId: rng.nextUInt32() % 8, flags: 2, lod: 0, boundsRadius: 1),
                to: entity
            )
            world.add(AIState(targetIndex: -1, state: 1, aggression: rng.nextFloat(), cooldown: 0), to: entity)
        case .projectile:
            world.add(
                Velocity(
                    vx: rng.nextFloat(in: -40...40),
                    vy: rng.nextFloat(in: -5...15),
                    vz: rng.nextFloat(in: -40...40)
                ),
                to: entity
            )
            world.add(Lifetime(remaining: rng.nextFloat(in: 0.5...4)), to: entity)
            world.add(
                Renderable(meshId: 200, materialId: 3, flags: 4, lod: 0, boundsRadius: 0.2),
                to: entity
            )
        case .debris:
            world.add(
                Velocity(
                    vx: rng.nextFloat(in: -8...8),
                    vy: rng.nextFloat(in: 0...6),
                    vz: rng.nextFloat(in: -8...8),
                    ay: -9.8
                ),
                to: entity
            )
            world.add(PhysicsBody(mass: rng.nextFloat(in: 0.2...8), friction: 0.4, restitution: 0.2, flags: 1), to: entity)
            world.add(
                Renderable(meshId: 300 + rng.nextUInt32() % 8, materialId: 5, flags: 8, lod: 1, boundsRadius: 0.4),
                to: entity
            )
        case .logic:
            world.add(Health(current: rng.nextFloat(in: 10...100), max: 100, regen: 0), to: entity)
            world.add(Team(id: UInt16(index % 4), flags: 1), to: entity)
        }
    }
}

/// Integrates velocity into transform. Typical multi-component simulation system.
public struct MovementSystem<W: WorldBackend>: System {
    public typealias World = W
    public init() {}

    public mutating func update(world: W, deltaTime: Float) {
        world.forEachMut(Transform.self, Velocity.self) { _, transform, velocity in
            velocity.vx += velocity.ax * deltaTime
            velocity.vy += velocity.ay * deltaTime
            velocity.vz += velocity.az * deltaTime
            transform.px += velocity.vx * deltaTime
            transform.py += velocity.vy * deltaTime
            transform.pz += velocity.vz * deltaTime
        }
    }
}

/// Applies a combat tick and regeneration so every Health value changes.
public struct HealthRegenSystem<W: WorldBackend>: System {
    public typealias World = W
    public init() {}

    public mutating func update(world: W, deltaTime: Float) {
        world.forEachMut(Health.self) { _, health in
            health.current -= 0.25
            if health.current < 0 { health.current = 0 }
            if health.current < health.max {
                health.current = min(health.max, health.current + health.regen * deltaTime)
            }
        }
    }
}

/// Updates NPC AI state: cooldown, stance, and a local target index.
public struct AISystem<W: WorldBackend>: System {
    public typealias World = W
    public init() {}

    public mutating func update(world: W, deltaTime: Float) {
        world.forEachMut(AIState.self) { entity, ai in
            ai.cooldown = max(0, ai.cooldown - deltaTime)
            ai.state = ai.aggression > 0.5 ? 2 : 1
            if ai.targetIndex < 0 {
                ai.targetIndex = Int32(entity.index)
            }
            ai.aggression = min(1, ai.aggression + 0.001)
        }
    }
}

/// Applies friction and gravity using PhysicsBody, and marks the body as simulated.
public struct PhysicsSystem<W: WorldBackend>: System {
    public typealias World = W
    public init() {}

    public mutating func update(world: W, deltaTime: Float) {
        world.forEachMut(Velocity.self, PhysicsBody.self) { _, velocity, body in
            let damp = max(0, 1 - body.friction * deltaTime)
            velocity.vx *= damp
            velocity.vz *= damp
            velocity.vy -= 9.8 * deltaTime / max(body.mass, 0.001)
            body.flags |= 1
        }
    }
}

/// Counts down Lifetime.remaining without despawning.
public struct LifetimeCountdownSystem<W: WorldBackend>: System {
    public typealias World = W
    public init() {}

    public mutating func update(world: W, deltaTime: Float) {
        world.forEachMut(Lifetime.self) { _, lifetime in
            lifetime.remaining -= deltaTime
        }
    }
}

/// Despawns entities whose Lifetime has expired. Collects first so iteration stays valid.
public enum LifetimeExpiry {
    @discardableResult
    public static func despawnExpired<W: WorldBackend>(in world: W) -> Int {
        var expired: [Entity] = []
        world.forEach(Lifetime.self) { entity, lifetime in
            if lifetime.remaining <= 0 {
                expired.append(entity)
            }
        }
        for entity in expired {
            world.destroyEntity(entity)
        }
        return expired.count
    }
}
