import BWECS
import BWMath
import simd

/// Local pose relative to the parent or floating origin.
public struct Transform: TrivialComponent {
    public var translation: Float3
    public var rotation: Quat
    public var scale: Float3

    public init(
        translation: Float3 = .zero,
        rotation: Quat = Quat(ix: 0, iy: 0, iz: 0, r: 1),
        scale: Float3 = Float3(repeating: 1)
    ) {
        self.translation = translation
        self.rotation = rotation
        self.scale = scale
    }

    public static let identity = Transform()

    public var matrix: Mat4 {
        Math.trs(translation: translation, rotation: rotation, scale: scale)
    }
}

/// Cached world matrix written by the transform system.
public struct LocalToWorld: TrivialComponent {
    public var matrix: Mat4

    public init(matrix: Mat4 = matrix_identity_float4x4) {
        self.matrix = matrix
    }
}

/// Linear and angular velocity in local units per second.
public struct Velocity: TrivialComponent {
    public var linear: Float3
    public var angular: Float3

    public init(linear: Float3 = .zero, angular: Float3 = .zero) {
        self.linear = linear
        self.angular = angular
    }
}

/// Authoritative large-world position. Pair with `Transform` for local simulation.
public struct WorldPose: TrivialComponent {
    public var position: WorldPosition

    public init(_ position: WorldPosition = .zero) {
        self.position = position
    }
}

/// Cell membership used by streaming and spatial queries.
public struct PartitionCoord: TrivialComponent {
    public var cell: CellCoord

    public init(_ cell: CellCoord = .zero) {
        self.cell = cell
    }
}

/// Marks the active camera or streaming interest source.
public struct StreamingSource: TrivialComponent {
    public var radiusCells: Int32

    public init(radiusCells: Int32 = 4) {
        self.radiusCells = radiusCells
    }
}
