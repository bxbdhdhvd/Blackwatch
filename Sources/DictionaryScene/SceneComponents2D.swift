import ECSCore

/// 2D position used by the dictionary-backed `Scene` API.
public struct PositionComponent: Component, Equatable {
    public var x: Float
    public var y: Float

    public init(x: Float = 0, y: Float = 0) {
        self.x = x
        self.y = y
    }
}

/// 2D velocity used by the dictionary-backed `Scene` API.
public struct VelocityComponent: Component, Equatable {
    public var dx: Float
    public var dy: Float

    public init(dx: Float = 0, dy: Float = 0) {
        self.dx = dx
        self.dy = dy
    }
}