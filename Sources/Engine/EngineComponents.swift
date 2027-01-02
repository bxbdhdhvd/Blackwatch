import RogueECS

/// Marks the entity `PlayerControlSystem` drives from the keyboard.
public struct Player: Component, Equatable {
    public init() {}
}

/// Hostile avatar. `FightAISystem` chases the player and swings when close.
public struct Enemy: Component, Equatable {
    public init() {}
}

/// Root of a blocky R6-style avatar. Body parts hang off this pose.
public struct Avatar: Component, Equatable {
    public init() {}
}

public enum BodyPartKind: UInt8, Sendable, Equatable {
    case head = 0
    case torso = 1
    case leftArm = 2
    case rightArm = 3
    case leftLeg = 4
    case rightLeg = 5
}

/// One cube of an R6 avatar. Local offset is in the parent avatar's space.
public struct BodyPart: Component, Equatable {
    public var parentIndex: UInt32
    public var parentVersion: UInt32
    public var kind: BodyPartKind
    public var localX: Float
    public var localY: Float
    public var localZ: Float

    public init(
        parentIndex: UInt32,
        parentVersion: UInt32,
        kind: BodyPartKind,
        localX: Float,
        localY: Float,
        localZ: Float
    ) {
        self.parentIndex = parentIndex
        self.parentVersion = parentVersion
        self.kind = kind
        self.localX = localX
        self.localY = localY
        self.localZ = localZ
    }
}

/// Perspective follow camera. `fovY` is vertical field of view in degrees.
public struct Camera: Component, Equatable {
    public var fovY: Float
    public var lookX: Float
    public var lookY: Float
    public var lookZ: Float

    public init(fovY: Float = 60, lookX: Float = 0, lookY: Float = 0, lookZ: Float = 0) {
        self.fovY = fovY
        self.lookX = lookX
        self.lookY = lookY
        self.lookZ = lookZ
    }
}

/// World pose in 3D. Rogue `Position` stays x/y; this engine component adds height.
public struct Position3: Component, Equatable {
    public var x: Float
    public var y: Float
    public var z: Float

    public init(x: Float = 0, y: Float = 0, z: Float = 0) {
        self.x = x
        self.y = y
        self.z = z
    }
}

/// Euler rotation in radians. Yaw turns around the up axis.
public struct Rotation3: Component, Equatable {
    public var pitch: Float
    public var yaw: Float
    public var roll: Float

    public init(pitch: Float = 0, yaw: Float = 0, roll: Float = 0) {
        self.pitch = pitch
        self.yaw = yaw
        self.roll = roll
    }
}

/// Linear speed in 3D. `Movement3System` applies this to `Position3`.
public struct Velocity3: Component, Equatable {
    public var dx: Float
    public var dy: Float
    public var dz: Float

    public init(dx: Float = 0, dy: Float = 0, dz: Float = 0) {
        self.dx = dx
        self.dy = dy
        self.dz = dz
    }
}

/// Mesh draw. `meshId` and `textureId` are keys in `Assets`; bytes stay there.
public struct MeshRef: Component, Equatable {
    public var meshId: UInt32
    public var textureId: UInt32
    public var scaleX: Float
    public var scaleY: Float
    public var scaleZ: Float

    public init(
        meshId: UInt32,
        textureId: UInt32,
        scaleX: Float = 1,
        scaleY: Float = 1,
        scaleZ: Float = 1
    ) {
        self.meshId = meshId
        self.textureId = textureId
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.scaleZ = scaleZ
    }
}

/// Punch / slash state. Cooldown and swing timers tick in `CombatSystem`.
public struct Attack: Component, Equatable {
    public var cooldown: Float
    public var swingRemaining: Float
    public var damage: Float
    public var range: Float
    public var cooldownLength: Float

    public init(
        cooldown: Float = 0,
        swingRemaining: Float = 0,
        damage: Float = 22,
        range: Float = 3.2,
        cooldownLength: Float = 0.45
    ) {
        self.cooldown = cooldown
        self.swingRemaining = swingRemaining
        self.damage = damage
        self.range = range
        self.cooldownLength = cooldownLength
    }
}

/// Brief hit flash. The renderer tints the avatar while this is above zero.
public struct HitFlash: Component, Equatable {
    public var remaining: Float

    public init(remaining: Float = 0.18) {
        self.remaining = remaining
    }
}

/// Jump and gravity state for an avatar root.
public struct Locomotion: Component, Equatable {
    public var grounded: Bool
    public var jumpQueued: Bool

    public init(grounded: Bool = true, jumpQueued: Bool = false) {
        self.grounded = grounded
        self.jumpQueued = jumpQueued
    }
}

/// Clip id for playback. The clip bytes stay in `Assets`; the voice stays in `Audio`.
public struct Sound: Component, Equatable {
    public var clipId: UInt32
    public var playing: Bool

    public init(clipId: UInt32, playing: Bool = false) {
        self.clipId = clipId
        self.playing = playing
    }
}
