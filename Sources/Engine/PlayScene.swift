import AppKit
import RogueECS

/// Builds the confirmation scene on a class `World`.
@MainActor
public enum PlayScene {
    public struct Handles {
        public var player: Entity
        public var camera: Entity
        public var playerTexture: UInt32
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
        _ = assets.registerMesh(named: "quad")
        _ = assets.registerClip(named: "tick")

        var player = world.spawn(name: "hero")
        world.setName("Player", on: player)
        if let live = world.entity(at: player.index) {
            player = live
        }
        world.add(Player(), to: player)
        world.add(Position(x: 0, y: 0), to: player)
        world.add(Velocity(), to: player)
        world.add(Sprite(textureId: playerTexture, width: 0.7, height: 0.7), to: player)
        world.add(Health(current: 80, maximum: 100, regenPerSecond: 4), to: player)

        let wanderers: [(String, Float, Float)] = [
            ("wanderer-a", -4.5, 2.2),
            ("wanderer-b", 3.8, -2.6),
            ("wanderer-c", -2.4, -3.4),
            ("wanderer-d", 5.1, 3.1),
            ("wanderer-e", 1.2, 4.4),
        ]
        for (name, x, y) in wanderers {
            let entity = world.spawn(name: name)
            world.add(Position(x: x, y: y), to: entity)
            world.add(Velocity(dx: 0.4, dy: -0.2), to: entity)
            world.add(Sprite(textureId: wandererTexture, width: 0.55, height: 0.55), to: entity)
            world.add(Health(current: 60, maximum: 100, regenPerSecond: 3), to: entity)
            world.add(AI(state: 0, targetX: x, targetY: y, thinkTimer: 0.4), to: entity)
            world.add(Physics(ax: 0, ay: 0, drag: 0.8), to: entity)
        }

        let crates: [(String, Float, Float)] = [
            ("crate-1", -6, -1),
            ("crate-2", 6.2, 1.4),
            ("crate-3", -1.5, 5.5),
            ("crate-4", 2.0, -5.2),
        ]
        for (name, x, y) in crates {
            let entity = world.spawn(name: name)
            world.add(Position(x: x, y: y), to: entity)
            world.add(Sprite(textureId: crateTexture, width: 0.8, height: 0.8), to: entity)
        }

        let scout = world.spawn(name: "scout")
        world.add(Position(x: -3, y: 0.5), to: scout)
        world.add(Velocity(dx: 1.8, dy: 0), to: scout)
        world.add(Sprite(textureId: scoutTexture, width: 0.45, height: 0.45), to: scout)
        world.add(Health(current: 40, maximum: 80, regenPerSecond: 2), to: scout)
        world.add(AI(state: 1, targetX: 2, targetY: 1, thinkTimer: 0.3), to: scout)
        world.add(Physics(ax: 0, ay: 0, drag: 0.7), to: scout)

        var camera = world.spawn(name: "Camera")
        world.setName("Play Camera", on: camera)
        if let live = world.entity(at: camera.index) {
            camera = live
        }
        world.add(Camera(zoom: 48), to: camera)
        world.add(Position(x: 0, y: 0), to: camera)

        return Handles(
            player: player,
            camera: camera,
            playerTexture: playerTexture,
            sparkTexture: sparkTexture
        )
    }
}
