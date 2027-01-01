import ECSCore

/// Builds a mixed gameplay scene into a dictionary `Scene`, mirroring `SceneBuilder` roles.
public enum DictionaryMixedScene {
    public static func spawn(into scene: Scene, config: SceneConfig) -> [Entity] {
        SceneComponents.registerAll()
        var rng = SceneRNG(seed: config.seed)
        var created: [Entity] = []
        created.reserveCapacity(config.entityCount)

        for i in 0..<config.entityCount {
            let entity = scene.createEntity()
            created.append(entity)
            attach(role: EntityRole.role(forEntityIndex: i), index: i, entity: entity, scene: scene, rng: &rng)
        }
        return created
    }

    public static func attach(
        role: EntityRole,
        index: Int,
        entity: Entity,
        scene: Scene,
        rng: inout SceneRNG
    ) {
        let px = rng.nextFloat(in: -500...500)
        let py = rng.nextFloat(in: 0...80)
        scene.add(PositionComponent(x: px, y: py), to: entity)

        switch role {
        case .staticProp:
            scene.add(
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
            scene.add(VelocityComponent(dx: rng.nextFloat(in: -3...3), dy: 0), to: entity)
            scene.add(Health(current: 100, max: 100, regen: 1), to: entity)
            scene.add(Team(id: UInt16(index % 4), flags: 0), to: entity)
            scene.add(
                Renderable(meshId: 100 + rng.nextUInt32() % 16, materialId: rng.nextUInt32() % 8, flags: 2, lod: 0, boundsRadius: 1),
                to: entity
            )
            scene.add(AIState(targetIndex: -1, state: 1, aggression: rng.nextFloat(), cooldown: 0), to: entity)
        case .projectile:
            scene.add(
                VelocityComponent(
                    dx: rng.nextFloat(in: -40...40),
                    dy: rng.nextFloat(in: -5...15)
                ),
                to: entity
            )
            scene.add(Lifetime(remaining: rng.nextFloat(in: 0.5...4)), to: entity)
            scene.add(Renderable(meshId: 200, materialId: 3, flags: 4, lod: 0, boundsRadius: 0.2), to: entity)
        case .debris:
            scene.add(
                VelocityComponent(
                    dx: rng.nextFloat(in: -8...8),
                    dy: rng.nextFloat(in: 0...6)
                ),
                to: entity
            )
            scene.add(PhysicsBody(mass: rng.nextFloat(in: 0.2...8), friction: 0.4, restitution: 0.2, flags: 1), to: entity)
            scene.add(
                Renderable(meshId: 300 + rng.nextUInt32() % 8, materialId: 5, flags: 8, lod: 1, boundsRadius: 0.4),
                to: entity
            )
        case .logic:
            scene.add(Health(current: rng.nextFloat(in: 10...100), max: 100, regen: 0), to: entity)
            scene.add(Team(id: UInt16(index % 4), flags: 1), to: entity)
        }
    }
}