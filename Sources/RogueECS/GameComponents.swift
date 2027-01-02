/// World-space pose. Movement writes these fields every tick.
public struct Position: Component, Equatable {
    public var x: Float
    public var y: Float

    public init(x: Float = 0, y: Float = 0) {
        self.x = x
        self.y = y
    }
}

/// Linear speed used by `MovementSystem`.
public struct Velocity: Component, Equatable {
    public var dx: Float
    public var dy: Float

    public init(dx: Float = 0, dy: Float = 0) {
        self.dx = dx
        self.dy = dy
    }
}

/// Hit points. `HealthSystem` regenerates toward `maximum`.
public struct Health: Component, Equatable {
    public var current: Float
    public var maximum: Float
    public var regenPerSecond: Float

    public init(current: Float = 80, maximum: Float = 100, regenPerSecond: Float = 5) {
        self.current = current
        self.maximum = maximum
        self.regenPerSecond = regenPerSecond
    }
}

/// Simple brain state. `AISystem` counts down `thinkTimer` and retargets.
public struct AI: Component, Equatable {
    public var state: UInt8
    public var targetX: Float
    public var targetY: Float
    public var thinkTimer: Float

    public init(state: UInt8 = 0, targetX: Float = 0, targetY: Float = 0, thinkTimer: Float = 1) {
        self.state = state
        self.targetX = targetX
        self.targetY = targetY
        self.thinkTimer = thinkTimer
    }
}

/// Acceleration and drag. `PhysicsSystem` integrates these into `Velocity`.
public struct Physics: Component, Equatable {
    public var ax: Float
    public var ay: Float
    public var drag: Float

    public init(ax: Float = 0, ay: Float = -9.8, drag: Float = 0.05) {
        self.ax = ax
        self.ay = ay
        self.drag = drag
    }
}

/// Seconds left before `LifetimeExpirySystem` despawns the entity.
public struct Lifetime: Component, Equatable {
    public var remaining: Float

    public init(remaining: Float = 10) {
        self.remaining = remaining
    }
}
