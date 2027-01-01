/// Authoritative large-world pose. `Float64` keeps millimeter-scale precision across hundreds of kilometers.
public struct WorldPosition: Hashable, Sendable, BitwiseCopyable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double = 0, y: Double = 0, z: Double = 0) {
        self.x = x
        self.y = y
        self.z = z
    }

    public init(_ v: Double3) {
        self.x = v.x
        self.y = v.y
        self.z = v.z
    }

    public var simd: Double3 {
        Double3(x, y, z)
    }

    public static let zero = WorldPosition()

    public static func + (lhs: WorldPosition, rhs: Double3) -> WorldPosition {
        WorldPosition(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }

    public static func - (lhs: WorldPosition, rhs: WorldPosition) -> Double3 {
        Double3(lhs.x - rhs.x, lhs.y - rhs.y, lhs.z - rhs.z)
    }

    public func localPosition(origin: WorldPosition) -> Float3 {
        let d = self - origin
        return Float3(Float(d.x), Float(d.y), Float(d.z))
    }

    public func cell(size: Double) -> CellCoord {
        CellCoord(
            x: Int32((x / size).rounded(.down)),
            y: Int32((y / size).rounded(.down)),
            z: Int32((z / size).rounded(.down))
        )
    }
}

/// Integer cell coordinate in the streamed world grid.
public struct CellCoord: Hashable, Sendable, BitwiseCopyable {
    public var x: Int32
    public var y: Int32
    public var z: Int32

    public init(x: Int32, y: Int32, z: Int32) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static let zero = CellCoord(x: 0, y: 0, z: 0)

    public func chebyshevDistance(to other: CellCoord) -> Int32 {
        max(abs(x - other.x), abs(y - other.y), abs(z - other.z))
    }

    public func manhattanDistance(to other: CellCoord) -> Int32 {
        abs(x - other.x) + abs(y - other.y) + abs(z - other.z)
    }
}

public struct AABB: Hashable, Sendable {
    public var min: Float3
    public var max: Float3

    public init(min: Float3, max: Float3) {
        self.min = min
        self.max = max
    }

    public var center: Float3 { (min + max) * 0.5 }
    public var extents: Float3 { (max - min) * 0.5 }

    public func contains(_ p: Float3) -> Bool {
        p.x >= min.x && p.y >= min.y && p.z >= min.z
            && p.x <= max.x && p.y <= max.y && p.z <= max.z
    }

    public func intersects(_ other: AABB) -> Bool {
        min.x <= other.max.x && max.x >= other.min.x
            && min.y <= other.max.y && max.y >= other.min.y
            && min.z <= other.max.z && max.z >= other.min.z
    }
}
