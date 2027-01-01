/// World-space pose used by simulation and rendering.
public struct Transform: Component, Equatable {
    public var px: Float
    public var py: Float
    public var pz: Float
    public var qx: Float
    public var qy: Float
    public var qz: Float
    public var qw: Float
    public var sx: Float
    public var sy: Float
    public var sz: Float

    public init(
        px: Float = 0, py: Float = 0, pz: Float = 0,
        qx: Float = 0, qy: Float = 0, qz: Float = 0, qw: Float = 1,
        sx: Float = 1, sy: Float = 1, sz: Float = 1
    ) {
        self.px = px
        self.py = py
        self.pz = pz
        self.qx = qx
        self.qy = qy
        self.qz = qz
        self.qw = qw
        self.sx = sx
        self.sy = sy
        self.sz = sz
    }
}

public struct Velocity: Component, Equatable {
    public var vx: Float
    public var vy: Float
    public var vz: Float
    public var ax: Float
    public var ay: Float
    public var az: Float

    public init(vx: Float = 0, vy: Float = 0, vz: Float = 0, ax: Float = 0, ay: Float = 0, az: Float = 0) {
        self.vx = vx
        self.vy = vy
        self.vz = vz
        self.ax = ax
        self.ay = ay
        self.az = az
    }
}

public struct Health: Component, Equatable {
    public var current: Float
    public var max: Float
    public var regen: Float

    public init(current: Float = 100, max: Float = 100, regen: Float = 0) {
        self.current = current
        self.max = max
        self.regen = regen
    }
}

public struct Team: Component, Equatable {
    public var id: UInt16
    public var flags: UInt16

    public init(id: UInt16 = 0, flags: UInt16 = 0) {
        self.id = id
        self.flags = flags
    }
}

public struct Renderable: Component, Equatable {
    public var meshId: UInt32
    public var materialId: UInt32
    public var flags: UInt32
    public var lod: UInt32
    public var boundsRadius: Float

    public init(meshId: UInt32 = 0, materialId: UInt32 = 0, flags: UInt32 = 0, lod: UInt32 = 0, boundsRadius: Float = 1) {
        self.meshId = meshId
        self.materialId = materialId
        self.flags = flags
        self.lod = lod
        self.boundsRadius = boundsRadius
    }
}

public struct AIState: Component, Equatable {
    public var targetIndex: Int32
    public var state: UInt32
    public var aggression: Float
    public var cooldown: Float

    public init(targetIndex: Int32 = -1, state: UInt32 = 0, aggression: Float = 0, cooldown: Float = 0) {
        self.targetIndex = targetIndex
        self.state = state
        self.aggression = aggression
        self.cooldown = cooldown
    }
}

public struct PhysicsBody: Component, Equatable {
    public var mass: Float
    public var friction: Float
    public var restitution: Float
    public var flags: UInt32

    public init(mass: Float = 1, friction: Float = 0.5, restitution: Float = 0.1, flags: UInt32 = 0) {
        self.mass = mass
        self.friction = friction
        self.restitution = restitution
        self.flags = flags
    }
}

public struct Lifetime: Component, Equatable {
    public var remaining: Float

    public init(remaining: Float = 1) {
        self.remaining = remaining
    }
}

/// Registers the scene component set so type ids stay stable across backends.
public enum SceneComponents {
    public static func registerAll() {
        _ = componentId(Transform.self)
        _ = componentId(Velocity.self)
        _ = componentId(Health.self)
        _ = componentId(Team.self)
        _ = componentId(Renderable.self)
        _ = componentId(AIState.self)
        _ = componentId(PhysicsBody.self)
        _ = componentId(Lifetime.self)
    }
}
