import AppKit
import RogueECS

/// Builds the confirmation scene on a class `World`.
@MainActor
public enum PlayScene {
    public struct Handles {
        public var player: Entity
        public var camera: Entity
        public var cubeMesh: UInt32
        public var sparkTexture: UInt32
    }

    public static func populate(world: World, assets: Assets) -> Handles {
        let playerTexture = assets.registerTexture(
            named: "player",
            color: NSColor(calibratedRed: 0.20, green: 0.85, blue: 0.95, alpha: 1)
        )
        let wandererTexture = assets.registerTexture(
            named: "wanderer",
            color: NSColor(calibratedRed: 0.98, green: 0.55, blue: 0.18, alpha: 1)
        )
        let crateTexture = assets.registerTexture(
            named: "crate",
            color: NSColor(calibratedRed: 0.62, green: 0.42, blue: 0.22, alpha: 1)
        )
        let sparkTexture = assets.registerTexture(
            named: "spark",
            color: NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.25, alpha: 1)
        )
        let scoutTexture = assets.registerTexture(
            named: "scout",
            color: NSColor(calibratedRed: 0.55, green: 0.85, blue: 0.35, alpha: 1)
        )
        let cubeMesh = assets.registerMesh(named: "cube")
        _ = assets.registerClip(named: "tick")

        var player = world.spawn(name: "hero")
        world.setName("Player", on: player)
        if let live = world.entity(at: player.index) {
            player = live
        }
        world.add(Player(), to: player)
        world.add(Position3(x: 0, y: 0.5, z: 0), to: player)
        world.add(Rotation3(), to: player)
        world.add(Velocity3(), to: player)
        world.add(MeshRef(meshId: cubeMesh, textureId: playerTexture, scaleX: 0.8, scaleY: 1.0, scaleZ: 0.8), to: player)
        world.add(Health(current: 80, maximum: 100, regenPerSecond: 4), to: player)

        let wanderers: [(String, Float, Float)] = [
            ("wanderer-a", -4.5, 2.2),
            ("wanderer-b", 3.8, -2.6),
            ("wanderer-c", -2.4, -3.4),
            ("wanderer-d", 5.1, 3.1),
            ("wanderer-e", 1.2, 4.4),
        ]
        for (name, x, z) in wanderers {
            let entity = world.spawn(name: name)
            world.add(Position(x: x, y: z), to: entity)
            world.add(Velocity(dx: 0.4, dy: -0.2), to: entity)
            world.add(Position3(x: x, y: 0.45, z: z), to: entity)
            world.add(Rotation3(), to: entity)
            world.add(MeshRef(meshId: cubeMesh, textureId: wandererTexture, scaleX: 0.7, scaleY: 0.9, scaleZ: 0.7), to: entity)
            world.add(Health(current: 60, maximum: 100, regenPerSecond: 3), to: entity)
            world.add(AI(state: 0, targetX: x, targetY: z, thinkTimer: 0.4), to: entity)
            world.add(Physics(ax: 0, ay: 0, drag: 0.8), to: entity)
        }

        let crates: [(String, Float, Float, Float)] = [
            ("crate-1", -6, 0.55, -1),
            ("crate-2", 6.2, 0.7, 1.4),
            ("crate-3", -1.5, 0.5, 5.5),
            ("crate-4", 2.0, 0.9, -5.2),
        ]
        for (name, x, y, z) in crates {
            let entity = world.spawn(name: name)
            world.add(Position3(x: x, y: y, z: z), to: entity)
            world.add(Rotation3(yaw: 0.4), to: entity)
            world.add(MeshRef(meshId: cubeMesh, textureId: crateTexture, scaleX: 1.1, scaleY: y * 2, scaleZ: 1.1), to: entity)
        }

        let scout = world.spawn(name: "scout")
        world.add(Position(x: -3, y: 0.5), to: scout)
        world.add(Velocity(dx: 1.8, dy: 0), to: scout)
        world.add(Position3(x: -3, y: 0.4, z: 0.5), to: scout)
        world.add(Rotation3(), to: scout)
        world.add(MeshRef(meshId: cubeMesh, textureId: scoutTexture, scaleX: 0.55, scaleY: 0.8, scaleZ: 0.55), to: scout)
        world.add(Health(current: 40, maximum: 80, regenPerSecond: 2), to: scout)
        world.add(AI(state: 1, targetX: 2, targetY: 1, thinkTimer: 0.3), to: scout)
        world.add(Physics(ax: 0, ay: 0, drag: 0.7), to: scout)

        var camera = world.spawn(name: "Camera")
        world.setName("Play Camera", on: camera)
        if let live = world.entity(at: camera.index) {
            camera = live
        }
        world.add(Camera(fovY: 60, lookX: 0, lookY: 0.5, lookZ: 0), to: camera)
        world.add(Position3(x: 0, y: 4.7, z: -8.5), to: camera)
        world.add(Rotation3(), to: camera)

        return Handles(
            player: player,
            camera: camera,
            cubeMesh: cubeMesh,
            sparkTexture: sparkTexture
        )
    }
}
