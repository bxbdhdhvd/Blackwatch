import BWECS
import BWMath
import simd

public struct MovementSystem: System {
    public var stage: SystemStage { .update }
    public var access: SystemAccess {
        .rw(read: [Velocity.self], write: [Transform.self, WorldPose.self])
    }

    public init() {}

    public func update(_ context: SystemContext) {
        let dt = context.dt
        context.world.query(Transform.self, Velocity.self).chunks { chunk in
            let transforms = chunk.write(Transform.self)
            let velocities = chunk.read(Velocity.self)
            for i in 0..<chunk.count {
                transforms[i].translation += velocities[i].linear * dt
            }
        }
        context.world.query(WorldPose.self, Velocity.self).chunks { chunk in
            let poses = chunk.write(WorldPose.self)
            let velocities = chunk.read(Velocity.self)
            for i in 0..<chunk.count {
                poses[i].position.x += Double(velocities[i].linear.x * dt)
                poses[i].position.y += Double(velocities[i].linear.y * dt)
                poses[i].position.z += Double(velocities[i].linear.z * dt)
            }
        }
    }
}

public struct TransformSystem: System {
    public var stage: SystemStage { .postUpdate }
    public var access: SystemAccess {
        .rw(read: [Transform.self, Parent.self], write: [LocalToWorld.self])
    }

    public init() {}

    public func update(_ context: SystemContext) {
        let world = context.world
        world.query().with(Transform.self).with(LocalToWorld.self).without(Parent.self).make().chunks { chunk in
            let transforms = chunk.read(Transform.self)
            let locals = chunk.write(LocalToWorld.self)
            for i in 0..<chunk.count {
                locals[i].matrix = transforms[i].matrix
            }
        }

        // One hierarchy level is enough for the current runtime; deeper trees iterate to convergence.
        world.query(Transform.self, LocalToWorld.self, Parent.self).chunks { chunk in
            let transforms = chunk.read(Transform.self)
            let parents = chunk.read(Parent.self)
            let locals = chunk.write(LocalToWorld.self)
            for i in 0..<chunk.count {
                let local = transforms[i].matrix
                if let parentMatrix = world.get(parents[i].entity, LocalToWorld.self)?.matrix {
                    locals[i].matrix = parentMatrix * local
                } else {
                    locals[i].matrix = local
                }
            }
        }
    }
}

public struct PartitionSystem: System {
    public var stage: SystemStage { .postUpdate }
    public var access: SystemAccess {
        .rw(read: [WorldPose.self], write: [PartitionCoord.self])
    }

    public var cellSize: Double

    public init(cellSize: Double = 256) {
        self.cellSize = cellSize
    }

    public func update(_ context: SystemContext) {
        let size = cellSize
        context.world.query(WorldPose.self, PartitionCoord.self).chunks { chunk in
            let poses = chunk.read(WorldPose.self)
            let cells = chunk.write(PartitionCoord.self)
            for i in 0..<chunk.count {
                cells[i].cell = poses[i].position.cell(size: size)
            }
        }
    }
}

public enum WorldRegistration {
    public static func register(in world: World) {
        world.register(Transform.self)
        world.register(LocalToWorld.self)
        world.register(Velocity.self)
        world.register(WorldPose.self)
        world.register(PartitionCoord.self)
        world.register(StreamingSource.self)
    }
}
