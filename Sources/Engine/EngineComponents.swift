import RogueECS

/// Marks the entity `PlayerControlSystem` drives from WASD.
public struct Player: Component, Equatable {
    public init() {}
}

/// Follow camera. `zoom` is pixels per world unit.
public struct Camera: Component, Equatable {
    public var zoom: Float

    public init(zoom: Float = 48) {
        self.zoom = zoom
    }
}

/// Colored rectangle. `textureId` is a key in `Assets`; the bytes stay there.
public struct Sprite: Component, Equatable {
    public var textureId: UInt32
    public var width: Float
    public var height: Float

    public init(textureId: UInt32, width: Float, height: Float) {
        self.textureId = textureId
        self.width = width
        self.height = height
    }
}

/// Mesh draw id. The mesh bytes stay in `Assets`.
public struct MeshRef: Component, Equatable {
    public var meshId: UInt32

    public init(meshId: UInt32) {
        self.meshId = meshId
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

/// Short-lived spark spawned by `SparkSpawnSystem` and removed by lifetime expiry.
public struct Spark: Component, Equatable {
    public init() {}
}
