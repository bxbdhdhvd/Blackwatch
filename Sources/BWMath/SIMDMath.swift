import simd

public typealias Float2 = SIMD2<Float>
public typealias Float3 = SIMD3<Float>
public typealias Float4 = SIMD4<Float>
public typealias Double3 = SIMD3<Double>
public typealias Quat = simd_quatf
public typealias Mat4 = simd_float4x4

public enum Math {
    @inlinable
    public static func clamp(_ value: Float, _ minValue: Float, _ maxValue: Float) -> Float {
        min(max(value, minValue), maxValue)
    }

    @inlinable
    public static func lengthSquared(_ v: Float3) -> Float {
        simd_length_squared(v)
    }

    @inlinable
    public static func length(_ v: Float3) -> Float {
        simd_length(v)
    }

    @inlinable
    public static func normalize(_ v: Float3) -> Float3 {
        simd_normalize(v)
    }

    @inlinable
    public static func dot(_ a: Float3, _ b: Float3) -> Float {
        simd_dot(a, b)
    }

    @inlinable
    public static func cross(_ a: Float3, _ b: Float3) -> Float3 {
        simd_cross(a, b)
    }

    @inlinable
    public static func translation(_ t: Float3) -> Mat4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(t.x, t.y, t.z, 1)
        return m
    }

    @inlinable
    public static func scale(_ s: Float3) -> Mat4 {
        simd_float4x4(diagonal: SIMD4(s.x, s.y, s.z, 1))
    }

    @inlinable
    public static func rotation(_ q: Quat) -> Mat4 {
        simd_matrix4x4(q)
    }

    @inlinable
    public static func trs(translation t: Float3, rotation r: Quat, scale s: Float3) -> Mat4 {
        translation(t) * rotation(r) * scale(s)
    }

    @inlinable
    public static func transformPoint(_ m: Mat4, _ p: Float3) -> Float3 {
        let r = m * SIMD4(p.x, p.y, p.z, 1)
        return Float3(r.x, r.y, r.z)
    }
}

public extension Quat {
    static var identityQuat: Quat { Quat(ix: 0, iy: 0, iz: 0, r: 1) }
}
