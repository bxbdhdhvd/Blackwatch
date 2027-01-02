import AppKit
import QuartzCore
import RogueECS

/// Owns the clock, input, play `World`, camera handle, assets, and audio.
/// Frame order: poll input, `world.update(deltaTime:)`, then draw.
@MainActor
public final class GameLoop: NSObject {
    public let input = Input()
    public let assets = Assets()
    public let audio = Audio()
    public let renderer = Renderer()
    public let window: Window

    public private(set) var world: World
    public private(set) var camera: Entity
    public private(set) var player: Entity

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var fps: Float = 60
    private var respawner: EnemyRespawnSystem

    public override init() {
        window = Window(title: "Blackwatch — rogue ECS fight", width: 1024, height: 680)
        world = World()
        let handles = PlayScene.populate(world: world, assets: assets)
        player = handles.player
        camera = handles.camera
        respawner = EnemyRespawnSystem(meshId: handles.cubeMesh, skins: handles.enemySkins)
        super.init()

        world.addSystem(PlayerControlSystem(input: input, speed: 8))
        world.addSystem(FightAISystem())
        world.addSystem(CombatSystem(input: input))
        world.addSystem(Movement3System())
        world.addSystem(AvatarPoseSystem())
        world.addSystem(DeathSystem())
        world.addSystem(respawner)
        world.addSystem(CameraFollowSystem())

        renderer.attach(to: window.metalView)
        window.onClose = {
            NSApp.terminate(nil)
        }
    }

    public func start() {
        window.show()
        lastTimestamp = 0
        let link = window.metalView.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        if renderer.metalReady {
            fputs("RoguePlay fight window open. WASD move, Space jump, click or F to punch.\n", stderr)
        } else {
            fputs("RoguePlay Metal failed: \(renderer.lastError ?? "unknown")\n", stderr)
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        let now = link.timestamp
        let raw: Float
        if lastTimestamp == 0 {
            raw = 1.0 / 60.0
        } else {
            raw = Float(now - lastTimestamp)
        }
        lastTimestamp = now
        let deltaTime = min(max(raw, 1.0 / 240.0), 1.0 / 20.0)
        if raw > 0 {
            fps = fps * 0.9 + (1.0 / raw) * 0.1
        }

        frame(deltaTime: deltaTime)
    }

    /// One frame: read input, update the play world, then draw.
    public func frame(deltaTime: Float) {
        input.poll(window: window)
        world.update(deltaTime: deltaTime)
        if let live = world.entity(at: player.index) {
            player = live
        } else {
            world.forEach(Player.self) { entity, _ in
                self.player = entity
            }
        }
        if let liveCamera = world.entity(at: camera.index) {
            camera = liveCamera
        }
        updateHUD()
        renderer.draw(world: world, camera: camera, assets: assets, view: window.metalView)
        window.hudView.needsDisplay = true
        _ = audio
    }

    private func updateHUD() {
        var playerLine = "player: missing"
        var health: Float = 0
        var maxHealth: Float = 100
        world.forEach(Player.self) { entity, _ in
            if let position = world.get(Position3.self, from: entity) {
                playerLine = String(
                    format: "player %@  index=%u  version=%u  pos=(%.2f, %.2f, %.2f)",
                    entity.name,
                    entity.index,
                    entity.version,
                    position.x,
                    position.y,
                    position.z
                )
            }
            if let hp = world.get(Health.self, from: entity) {
                health = hp.current
                maxHealth = hp.maximum
            }
        }
        var enemies: [String] = []
        world.forEach(Enemy.self) { entity, _ in
            let hp = world.get(Health.self, from: entity)?.current ?? 0
            enemies.append(String(format: "%@ %.0f", entity.name, hp))
        }
        window.hudView.playerHealth = health
        window.hudView.playerMaxHealth = maxHealth
        window.hudView.lines = [
            "Blackwatch  ·  rogue ECS Roblox-style fight",
            String(format: "entities %d    fps %.0f    enemies %d", world.entityCount, fps, enemies.count),
            playerLine,
            enemies.isEmpty ? "enemies: none" : "enemies: " + enemies.joined(separator: "   "),
            "WASD move  ·  Space jump  ·  click or F punch. Enemies chase and hit back.",
        ]
    }
}
