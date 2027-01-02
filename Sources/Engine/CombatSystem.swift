import Foundation
import RogueECS

/// Player punch / slash, enemy swings, hit flash, knockback, and health damage.
public final class CombatSystem: System {
    public let input: Input

    public init(input: Input) {
        self.input = input
    }

    public func update(world: World, deltaTime: Float) {
        tickTimers(world: world, deltaTime: deltaTime)
        if input.attackPressed {
            tryPlayerAttack(world: world)
        }
        tryEnemyAttacks(world: world)
    }

    private func tickTimers(world: World, deltaTime: Float) {
        world.forEachMut(Attack.self) { _, attack in
            attack.cooldown = max(0, attack.cooldown - deltaTime)
            attack.swingRemaining = max(0, attack.swingRemaining - deltaTime)
        }
        world.forEachMut(HitFlash.self) { _, flash in
            flash.remaining = max(0, flash.remaining - deltaTime)
        }
    }

    private func tryPlayerAttack(world: World) {
        var player: Entity?
        world.forEach(Player.self) { entity, _ in
            player = entity
        }
        guard let player,
              var attack = world.get(Attack.self, from: player),
              attack.cooldown <= 0,
              let origin = world.get(Position3.self, from: player)
        else { return }

        attack.cooldown = attack.cooldownLength
        attack.swingRemaining = 0.22
        world.set(attack, on: player)

        let yaw = world.get(Rotation3.self, from: player)?.yaw ?? 0
        let forwardX = sin(yaw)
        let forwardZ = cos(yaw)

        world.forEach(Enemy.self) { enemy, _ in
            guard let pose = world.get(Position3.self, from: enemy) else { return }
            let dx = pose.x - origin.x
            let dz = pose.z - origin.z
            let dist = sqrt(dx * dx + dz * dz)
            guard dist <= attack.range, dist > 0.001 else { return }
            let facing = (dx * forwardX + dz * forwardZ) / dist
            guard facing > -0.15 else { return }
            applyHit(world: world, target: enemy, from: origin, damage: attack.damage, knock: 7)
        }
    }

    private func tryEnemyAttacks(world: World) {
        var player: Entity?
        var playerPose = Position3()
        world.forEach(Player.self) { entity, _ in
            player = entity
            playerPose = world.get(Position3.self, from: entity) ?? Position3()
        }
        guard let player else { return }

        world.forEach(Enemy.self) { enemy, _ in
            guard var attack = world.get(Attack.self, from: enemy),
                  attack.cooldown <= 0,
                  let pose = world.get(Position3.self, from: enemy)
            else { return }
            let dx = playerPose.x - pose.x
            let dz = playerPose.z - pose.z
            let dist = sqrt(dx * dx + dz * dz)
            guard dist <= attack.range else { return }
            attack.cooldown = attack.cooldownLength
            attack.swingRemaining = 0.22
            world.set(attack, on: enemy)
            applyHit(world: world, target: player, from: pose, damage: attack.damage, knock: 5)
        }
    }

    private func applyHit(world: World, target: Entity, from origin: Position3, damage: Float, knock: Float) {
        if var health = world.get(Health.self, from: target) {
            health.current = max(0, health.current - damage)
            world.set(health, on: target)
        }
        world.set(HitFlash(remaining: 0.2), on: target)
        if let pose = world.get(Position3.self, from: target),
           var velocity = world.get(Velocity3.self, from: target) {
            let dx = pose.x - origin.x
            let dz = pose.z - origin.z
            let dist = max(0.001, sqrt(dx * dx + dz * dz))
            velocity.dx += (dx / dist) * knock
            velocity.dz += (dz / dist) * knock
            velocity.dy += 2.2
            world.set(velocity, on: target)
        }
    }
}

/// Despawns avatars at 0 health, including their R6 body parts.
public struct DeathSystem: System {
    public init() {}

    public func update(world: World, deltaTime: Float) {
        var dead: [Entity] = []
        world.forEach(Avatar.self) { entity, _ in
            if let health = world.get(Health.self, from: entity), health.current <= 0 {
                if world.has(Player.self, on: entity) {
                    var restored = health
                    restored.current = restored.maximum
                    world.set(restored, on: entity)
                    world.set(HitFlash(remaining: 0.25), on: entity)
                } else {
                    dead.append(entity)
                }
            }
        }
        guard !dead.isEmpty else { return }

        var parts: [Entity] = []
        world.forEach(BodyPart.self) { entity, part in
            if dead.contains(where: { $0.index == part.parentIndex && $0.version == part.parentVersion }) {
                parts.append(entity)
            }
        }
        world.despawns(parts)
        world.despawns(dead)
    }
}

/// Brings a fallen enemy back so the fight stays visible.
public final class EnemyRespawnSystem: System {
    public var meshId: UInt32
    public var skins: [(shirt: UInt32, pants: UInt32, skin: UInt32)]
    private var wait: Float = 0
    private var serial: Int = 0

    public init(meshId: UInt32, skins: [(shirt: UInt32, pants: UInt32, skin: UInt32)]) {
        self.meshId = meshId
        self.skins = skins
    }

    public func update(world: World, deltaTime: Float) {
        var live = 0
        world.forEach(Enemy.self) { _, _ in live += 1 }
        if live >= 3 {
            wait = 0
            return
        }
        wait += deltaTime
        guard wait >= 1.4 else { return }
        wait = 0
        serial += 1
        let skin = skins[serial % skins.count]
        let angle = Float(serial) * 1.9
        PlayScene.spawnAvatar(
            world: world,
            name: "Enemy \(serial)",
            x: cos(angle) * 8,
            z: sin(angle) * 8,
            yaw: angle + .pi,
            meshId: meshId,
            shirt: skin.shirt,
            pants: skin.pants,
            skin: skin.skin,
            health: 60,
            enemy: true
        )
    }
}
