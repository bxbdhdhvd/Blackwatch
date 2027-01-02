import Foundation
import simd

enum Math3D {
    static func perspective(fovYDegrees: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let fov = fovYDegrees * .pi / 180
        let yScale = 1 / tan(fov * 0.5)
        let xScale = yScale / max(aspect, 0.001)
        let zRange = far - near
        let zScale = -far / zRange
        let wzScale = -far * near / zRange
        return simd_float4x4(columns: (
            SIMD4(xScale, 0, 0, 0),
            SIMD4(0, yScale, 0, 0),
            SIMD4(0, 0, zScale, -1),
            SIMD4(0, 0, wzScale, 0)
        ))
    }

    static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let forward = simd_normalize(target - eye)
        let right = simd_normalize(simd_cross(forward, up))
        let trueUp = simd_cross(right, forward)
        return simd_float4x4(columns: (
            SIMD4(right.x, trueUp.x, -forward.x, 0),
            SIMD4(right.y, trueUp.y, -forward.y, 0),
            SIMD4(right.z, trueUp.z, -forward.z, 0),
            SIMD4(-simd_dot(right, eye), -simd_dot(trueUp, eye), simd_dot(forward, eye), 1)
        ))
    }

    static func translation(_ t: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(t.x, t.y, t.z, 1)
        return m
    }

    static func scale(_ s: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(diagonal: SIMD4(s.x, s.y, s.z, 1))
    }

    static func rotationYawPitchRoll(yaw: Float, pitch: Float, roll: Float) -> simd_float4x4 {
        let cy = cos(yaw), sy = sin(yaw)
        let cp = cos(pitch), sp = sin(pitch)
        let cr = cos(roll), sr = sin(roll)
        let yawM = simd_float4x4(columns: (
            SIMD4(cy, 0, -sy, 0),
            SIMD4(0, 1, 0, 0),
            SIMD4(sy, 0, cy, 0),
            SIMD4(0, 0, 0, 1)
        ))
        let pitchM = simd_float4x4(columns: (
            SIMD4(1, 0, 0, 0),
            SIMD4(0, cp, sp, 0),
            SIMD4(0, -sp, cp, 0),
            SIMD4(0, 0, 0, 1)
        ))
        let rollM = simd_float4x4(columns: (
            SIMD4(cr, sr, 0, 0),
            SIMD4(-sr, cr, 0, 0),
            SIMD4(0, 0, 1, 0),
            SIMD4(0, 0, 0, 1)
        ))
        return yawM * pitchM * rollM
    }
}
