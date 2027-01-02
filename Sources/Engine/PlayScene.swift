import AppKit
import RogueECS

/// Builds the Roblox-style fight scene on a class `World`.
public enum PlayScene {
    public struct Handles {
        public var player: Entity
        public var camera: Entity
        public var cubeMesh: UInt32
        public var enemySkins: [(shirt: UInt32, pants: UInt32, skin: UInt32)]
    }

    @MainActor
    public static func populate(world: World, assets: Assets) -> Handles {
        let cubeMesh = assets.registerMesh(named: "cube")
        _ = assets.registerClip(named: "hit")

        let skin = assets.registerTexture(named: "skin", color: NSColor(calibratedRed: 0.96, green: 0.80, blue: 0.22, alpha: 1))
        let shirt = assets.registerTexture(named: "shirt", color: NSColor(calibratedRed: 0.13, green: 0.45, blue: 0.85, alpha: 1))
        let pants = assets.registerTexture(named: "pants", color: NSColor(calibratedRed: 0.18, green: 0.62, blue: 0.28, alpha: 1))
        let grass = assets.registerTexture(named: "grass", color: NSColor(calibratedRed: 0.29, green: 0.58, blue: 0.24, alpha: 1))
        let stud = assets.registerTexture(named: "stud", color: NSColor(calibratedRed: 0.36, green: 0.68, blue: 0.30, alpha: 1))
        let brick = assets.registerTexture(named: "brick", color: NSColor(calibratedRed: 0.55, green: 0.55, blue: 0.58, alpha: 1))
        let crate = assets.registerTexture(named: "crate", color: NSColor(calibratedRed: 0.72, green: 0.48, blue: 0.22, alpha: 1))

        let redShirt = assets.registerTexture(named: "red-shirt", color: NSColor(calibratedRed: 0.82, green: 0.16, blue: 0.16, alpha: 1))
        let blackPants = assets.registerTexture(named: "black-pants", color: NSColor(calibratedRed: 0.12, green: 0.12, blue: 0.14, alpha: 1))
        let orangeShirt = assets.registerTexture(named: "orange-shirt", color: NSColor(calibratedRed: 0.95, green: 0.48, blue: 0.12, alpha: 1))
        let navyPants = assets.registerTexture(named: "navy-pants", color: NSColor(calibratedRed: 0.12, green: 0.18, blue: 0.42, alpha: 1))
        let purpleShirt = assets.registerTexture(named: "purple-shirt", color: NSColor(calibratedRed: 0.55, green: 0.22, blue: 0.78, alpha: 1))
        let whitePants = assets.registerTexture(named: "white-pants", color: NSColor(calibratedRed: 0.86, green: 0.86, blue: 0.88, alpha: 1))

        spawnBaseplate(world: world, meshId: cubeMesh, grass: grass, stud: stud)
        spawnProp(world: world, name: "Wall A", meshId: cubeMesh, textureId: brick, x: -8, y: 2, z: 4, sx: 6, sy: 4, sz: 1)
        spawnProp(world: world, name: "Wall B", meshId: cubeMesh, textureId: brick, x: 9, y: 1.5, z: -3, sx: 1, sy: 3, sz: 7)
        spawnProp(world: world, name: "Crate", meshId: cubeMesh, textureId: crate, x: 3.5, y: 0.7, z: -4.5, sx: 1.4, sy: 1.4, sz: 1.4)
        spawnProp(world: world, name: "Block", meshId: cubeMesh, textureId: brick, x: -4, y: 1, z: -6, sx: 2, sy: 2, sz: 2)

        var player = spawnAvatar(
            world: world,
            name: "Player",
            x: 0,
            z: 0,
            yaw: 0,
            meshId: cubeMesh,
            shirt: shirt,
            pants: pants,
            skin: skin,
            health: 160,
            enemy: false
        )
        world.setName("Player", on: player)
        if let live = world.entity(at: player.index) {
            player = live
        }
        world.add(Player(), to: player)

        _ = spawnAvatar(world: world, name: "Noob Raider", x: -6.5, z: 5.5, yaw: .pi, meshId: cubeMesh, shirt: redShirt, pants: blackPants, skin: skin, health: 60, enemy: true)
        _ = spawnAvatar(world: world, name: "Brick Brawler", x: 6.8, z: 6.0, yaw: .pi, meshId: cubeMesh, shirt: orangeShirt, pants: navyPants, skin: skin, health: 60, enemy: true)
        _ = spawnAvatar(world: world, name: "Guest Slasher", x: 1.2, z: 11.0, yaw: .pi, meshId: cubeMesh, shirt: purpleShirt, pants: whitePants, skin: skin, health: 60, enemy: true)

        var camera = world.spawn(name: "Camera")
        world.setName("Play Camera", on: camera)
        if let live = world.entity(at: camera.index) {
            camera = live
        }
        world.add(Camera(fovY: 62, lookX: 0, lookY: 2.1, lookZ: 0), to: camera)
        world.add(Position3(x: 1.8, y: 5.2, z: -12.5), to: camera)
        world.add(Rotation3(), to: camera)

        return Handles(
            player: player,
            camera: camera,
            cubeMesh: cubeMesh,
            enemySkins: [
                (redShirt, blackPants, skin),
                (orangeShirt, navyPants, skin),
                (purpleShirt, whitePants, skin),
            ]
        )
    }

    @discardableResult
    public static func spawnAvatar(
        world: World,
        name: String,
        x: Float,
        z: Float,
        yaw: Float,
        meshId: UInt32,
        shirt: UInt32,
        pants: UInt32,
        skin: UInt32,
        health: Float,
        enemy: Bool
    ) -> Entity {
        let root = world.spawn(name: name)
        world.add(Avatar(), to: root)
        world.add(Position3(x: x, y: 0, z: z), to: root)
        world.add(Rotation3(yaw: yaw), to: root)
        world.add(Velocity3(), to: root)
        world.add(Locomotion(), to: root)
        world.add(Health(current: health, maximum: health, regenPerSecond: 0), to: root)
        world.add(Attack(damage: enemy ? 4 : 24, range: enemy ? 2.6 : 4.0, cooldownLength: enemy ? 1.1 : 0.35), to: root)
        world.add(HitFlash(remaining: 0), to: root)
        if enemy {
            world.add(Enemy(), to: root)
        }

        addPart(world: world, parent: root, name: "\(name) Head", kind: .head, meshId: meshId, textureId: skin, local: (0, 4.55, 0), scale: (1.2, 1.2, 1.2))
        addPart(world: world, parent: root, name: "\(name) Torso", kind: .torso, meshId: meshId, textureId: shirt, local: (0, 3.0, 0), scale: (2.0, 2.0, 1.0))
        addPart(world: world, parent: root, name: "\(name) Left Arm", kind: .leftArm, meshId: meshId, textureId: skin, local: (-1.5, 3.0, 0), scale: (1.0, 2.0, 1.0))
        addPart(world: world, parent: root, name: "\(name) Right Arm", kind: .rightArm, meshId: meshId, textureId: skin, local: (1.5, 3.0, 0), scale: (1.0, 2.0, 1.0))
        addPart(world: world, parent: root, name: "\(name) Left Leg", kind: .leftLeg, meshId: meshId, textureId: pants, local: (-0.5, 1.0, 0), scale: (1.0, 2.0, 1.0))
        addPart(world: world, parent: root, name: "\(name) Right Leg", kind: .rightLeg, meshId: meshId, textureId: pants, local: (0.5, 1.0, 0), scale: (1.0, 2.0, 1.0))
        return root
    }

    private static func addPart(
        world: World,
        parent: Entity,
        name: String,
        kind: BodyPartKind,
        meshId: UInt32,
        textureId: UInt32,
        local: (Float, Float, Float),
        scale: (Float, Float, Float)
    ) {
        let part = world.spawn(name: name)
        world.add(
            BodyPart(
                parentIndex: parent.index,
                parentVersion: parent.version,
                kind: kind,
                localX: local.0,
                localY: local.1,
                localZ: local.2
            ),
            to: part
        )
        world.add(Position3(x: local.0, y: local.1, z: local.2), to: part)
        world.add(Rotation3(), to: part)
        world.add(MeshRef(meshId: meshId, textureId: textureId, scaleX: scale.0, scaleY: scale.1, scaleZ: scale.2), to: part)
    }

    private static func spawnBaseplate(world: World, meshId: UInt32, grass: UInt32, stud: UInt32) {
        let plate = world.spawn(name: "Baseplate")
        world.add(Position3(x: 0, y: -0.25, z: 0), to: plate)
        world.add(Rotation3(), to: plate)
        world.add(MeshRef(meshId: meshId, textureId: grass, scaleX: 40, scaleY: 0.5, scaleZ: 40), to: plate)

        for ix in -8...8 {
            for iz in -8...8 {
                let studEntity = world.spawn(name: "Stud")
                world.add(Position3(x: Float(ix) * 2, y: 0.06, z: Float(iz) * 2), to: studEntity)
                world.add(Rotation3(), to: studEntity)
                world.add(MeshRef(meshId: meshId, textureId: stud, scaleX: 0.38, scaleY: 0.12, scaleZ: 0.38), to: studEntity)
            }
        }
    }

    private static func spawnProp(
        world: World,
        name: String,
        meshId: UInt32,
        textureId: UInt32,
        x: Float,
        y: Float,
        z: Float,
        sx: Float,
        sy: Float,
        sz: Float
    ) {
        let prop = world.spawn(name: name)
        world.add(Position3(x: x, y: y, z: z), to: prop)
        world.add(Rotation3(), to: prop)
        world.add(MeshRef(meshId: meshId, textureId: textureId, scaleX: sx, scaleY: sy, scaleZ: sz), to: prop)
    }
}
