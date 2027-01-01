import BWMath
import BWECS

/// Recenter local Float32 poses when the camera travels far from the origin.
public struct FloatingOrigin: Sendable {
    public var origin: WorldPosition
    public var threshold: Double

    public init(origin: WorldPosition = .zero, threshold: Double = 2048) {
        self.origin = origin
        self.threshold = threshold
    }

    public mutating func update(world: World, camera: WorldPosition) -> Bool {
        let delta = camera - origin
        let distance = (delta.x * delta.x + delta.y * delta.y + delta.z * delta.z).squareRoot()
        guard distance >= threshold else { return false }

        origin = camera
        world.query(Transform.self, WorldPose.self).chunks { chunk in
            let transforms = chunk.write(Transform.self)
            let poses = chunk.read(WorldPose.self)
            for i in 0..<chunk.count {
                transforms[i].translation = poses[i].position.localPosition(origin: origin)
            }
        }
        return true
    }
}
