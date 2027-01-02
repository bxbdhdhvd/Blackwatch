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
    private var sparkSpawner: SparkSpawnSystem

    public override init() {
        window = Window(title: "Blackwatch — rogue ECS", width: 960, height: 640)
        world = World()
        let handles = PlayScene.populate(world: world, assets: assets)
        player = handles.player
        camera = handles.camera
        sparkSpawner = SparkSpawnSystem(textureId: handles.sparkTexture, targetCount: 8, player: handles.player)
        super.init()

        world.addSystem(PlayerControlSystem(input: input, speed: 6))
        addGameplaySystems(to: world)
        world.addSystem(sparkSpawner)
        world.addSystem(CameraFollowSystem())

        window.view.drawHandler = { [weak self] bounds in
            self?.draw(in: bounds)
        }
        window.onClose = {
            NSApp.terminate(nil)
        }
    }

    public func start() {
        window.show()
        lastTimestamp = 0
        let link = window.view.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        fputs("RoguePlay window open. WASD or arrows move the player.\n", stderr)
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
        }
        if let liveCamera = world.entity(at: camera.index) {
            camera = liveCamera
        }
        window.view.needsDisplay = true
        _ = audio
    }

    private func draw(in bounds: NSRect) {
        renderer.draw(
            world: world,
            camera: camera,
            assets: assets,
            bounds: bounds,
            fps: fps,
            hint: "WASD or arrows move the cyan player. Orange wanderers, green scout, crates, yellow sparks."
        )
    }
}
