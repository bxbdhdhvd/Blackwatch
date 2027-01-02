import AppKit

/// Solid fill used as a stand-in material. Bytes live here; components store the id.
public struct Texture {
    public var id: UInt32
    public var name: String
    public var color: NSColor
}

/// Mesh stand-in. The GPU buffers live in `Renderer`; this table owns the id.
public struct Mesh {
    public var id: UInt32
    public var name: String
}

/// Clip stand-in. Playback voices stay in `Audio`.
public struct Clip {
    public var id: UInt32
    public var name: String
}

/// Asset tables keyed by integer id. The window and GPU stay outside the world.
@MainActor
public final class Assets {
    private var texturesById: [UInt32: Texture] = [:]
    private var meshesById: [UInt32: Mesh] = [:]
    private var clipsById: [UInt32: Clip] = [:]
    private var nextTexture: UInt32 = 1
    private var nextMesh: UInt32 = 1
    private var nextClip: UInt32 = 1

    public init() {}

    @discardableResult
    public func registerTexture(named name: String, color: NSColor) -> UInt32 {
        let id = nextTexture
        nextTexture += 1
        texturesById[id] = Texture(id: id, name: name, color: color)
        return id
    }

    @discardableResult
    public func registerMesh(named name: String) -> UInt32 {
        let id = nextMesh
        nextMesh += 1
        meshesById[id] = Mesh(id: id, name: name)
        return id
    }

    @discardableResult
    public func registerClip(named name: String) -> UInt32 {
        let id = nextClip
        nextClip += 1
        clipsById[id] = Clip(id: id, name: name)
        return id
    }

    public func texture(id: UInt32) -> Texture? {
        texturesById[id]
    }

    public func mesh(id: UInt32) -> Mesh? {
        meshesById[id]
    }

    public func clip(id: UInt32) -> Clip? {
        clipsById[id]
    }
}
