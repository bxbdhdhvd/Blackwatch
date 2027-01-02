import Foundation
import RogueECS

/// Gravity, jump, and ground clamp for avatars, then integrate `Velocity3`.
public struct Movement3System: System {
    public var gravity: Float
    public var jumpSpeed: Float

    public init(gravity: Float = -32, jumpSpeed: Float = 11) {
        self.gravity = gravity
        self.jumpSpeed = jumpSpeed
    }

    public func update(world: World, deltaTime: Float) {
        world.forEachMut(Avatar.self, Velocity3.self) { entity, _, velocity in
            velocity.dy += self.gravity * deltaTime
            if var locomotion = world.get(Locomotion.self, from: entity) {
                if locomotion.jumpQueued && locomotion.grounded {
                    velocity.dy = self.jumpSpeed
                    locomotion.grounded = false
                }
                locomotion.jumpQueued = false
                world.set(locomotion, on: entity)
            }
        }
        world.forEachMut(Position3.self, Velocity3.self) { entity, position, velocity in
            guard world.has(Avatar.self, on: entity) else { return }
            position.x += velocity.dx * deltaTime
            position.y += velocity.dy * deltaTime
            position.z += velocity.dz * deltaTime
            if position.y <= 0 {
                position.y = 0
                velocity.dy = 0
                if var locomotion = world.get(Locomotion.self, from: entity) {
                    locomotion.grounded = true
                    world.set(locomotion, on: entity)
                }
            } else if var locomotion = world.get(Locomotion.self, from: entity) {
                locomotion.grounded = false
                world.set(locomotion, on: entity)
            }
            let limit: Float = 18
            position.x = min(max(position.x, -limit), limit)
            position.z = min(max(position.z, -limit), limit)
        }
    }
}

/// Places each R6 body part from its parent avatar pose, plus a punch swing on the right arm.
public struct AvatarPoseSystem: System {
    public init() {}

    public func update(world: World, deltaTime: Float) {
        var posed: [(Entity, Position3, Rotation3)] = []
        world.forEach(BodyPart.self) { entity, part in
            let parent = Entity(index: part.parentIndex, name: "", version: part.parentVersion)
            guard world.isAlive(parent),
                  let parentPose = world.get(Position3.self, from: parent)
            else { return }
            let yaw = world.get(Rotation3.self, from: parent)?.yaw ?? 0
            let localX = part.localX
            var localY = part.localY
            var localZ = part.localZ
            var pitch: Float = 0
            if part.kind == .rightArm, let attack = world.get(Attack.self, from: parent), attack.swingRemaining > 0 {
                let t = min(1, attack.swingRemaining / 0.22)
                pitch = -1.1 * t
                localZ += 0.55 * t
                localY += 0.15 * t
            }
            let cy = cos(yaw)
            let sy = sin(yaw)
            let pose = Position3(
                x: parentPose.x + localX * cy + localZ * sy,
                y: parentPose.y + localY,
                z: parentPose.z - localX * sy + localZ * cy
            )
            posed.append((entity, pose, Rotation3(pitch: pitch, yaw: yaw, roll: 0)))
        }
        for (entity, pose, rotation) in posed {
            world.set(pose, on: entity)
            world.set(rotation, on: entity)
        }
    }
}
