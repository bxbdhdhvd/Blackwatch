import BWCore
import BWJobs
import BWECS
import BWWorld
import BWPlatform
import BWRender
import BWMath

public struct EngineConfig: Sendable {
    public var targetHz: Double
    public var headless: Bool
    public var maxFrames: Int
    public var seedEntities: Int
    public var window: WindowConfig

    public init(
        targetHz: Double = 120,
        headless: Bool = true,
        maxFrames: Int = 120,
        seedEntities: Int = 10_000,
        window: WindowConfig = WindowConfig()
    ) {
        self.targetHz = targetHz
        self.headless = headless
        self.maxFrames = maxFrames
        self.seedEntities = seedEntities
        self.window = window
    }
}

public final class Engine: @unchecked Sendable {
    public let config: EngineConfig
    public let world = World()
    public let scheduler: Scheduler
    public let jobs: JobSystem
    public let streamer: WorldStreamer
    public var origin = FloatingOrigin()
    public private(set) var stats = FrameStats()

    private let pacer: FramePacer
    private let host: any PlatformHost
    private let renderer: any RenderDevice

    #if os(macOS)
    private var appleHost: AppleHost?
    #endif

    public init(config: EngineConfig = EngineConfig()) {
        self.config = config
        self.jobs = JobSystem.shared
        self.scheduler = Scheduler(jobs: jobs)
        self.streamer = WorldStreamer()
        self.pacer = FramePacer(targetHz: config.targetHz)

        WorldRegistration.register(in: world)
        scheduler.add(MovementSystem())
        scheduler.add(PartitionSystem(cellSize: streamer.cellSize))
        scheduler.add(TransformSystem())

        if config.headless {
            self.host = HeadlessHost(maxFrames: config.maxFrames)
            self.renderer = NullRenderDevice()
        } else {
            #if os(macOS)
            let apple = AppleHost(config: config.window)
            self.appleHost = apple
            self.host = apple
            if let metal = MetalRenderDevice(layer: apple.metalLayer) {
                self.renderer = metal
            } else {
                self.renderer = NullRenderDevice()
            }
            #else
            self.host = HeadlessHost(maxFrames: config.maxFrames)
            self.renderer = NullRenderDevice()
            #endif
        }

        seedWorld()
    }

    public func run() {
        Log.info("Blackwatch starting at \(Int(config.targetHz)) Hz, backend \(renderer.backendName)")
        while !host.shouldClose {
            step()
        }
        Log.info("Blackwatch stopped after \(stats.frameIndex) frames")
    }

    public func step() {
        let start = pacer.beginFrame()
        host.pumpEvents()
        world.beginFrame()

        let camera = cameraPose()
        _ = origin.update(world: world, camera: camera)
        streamer.update(world: world, origin: origin.origin)

        let dt = Float(1.0 / config.targetHz)
        scheduler.run(world: world, dt: dt)

        renderer.beginFrame()
        renderer.clear(.blackwatch)
        renderer.drawVisibleInstances(world.query(LocalToWorld.self).entityCount)
        renderer.endFrame()

        let frameMs = start.milliseconds(until: Instant.now())
        let pacedMs = config.headless ? pacer.endFrame(start: start) : frameMs
        if !config.headless {
            _ = pacer.endFrame(start: start)
        }

        stats.frameIndex += 1
        stats.deltaSeconds = 1.0 / config.targetHz
        stats.cpuMilliseconds = frameMs
        stats.sleepMilliseconds = max(0, pacedMs - frameMs)
        stats.liveEntities = world.liveEntityCount
        if frameMs > (1000.0 / config.targetHz) * 1.15 {
            stats.droppedFrames += 1
        }
    }

    private func seedWorld() {
        let camera = world.create()
        world.set(camera, Transform.identity)
        world.set(camera, LocalToWorld())
        world.set(camera, WorldPose(.zero))
        world.set(camera, PartitionCoord(.zero))
        world.set(camera, StreamingSource(radiusCells: 2))
        world.set(camera, Name("camera"))
        world.insertResource(stats)

        // Extra simulated agents keep the ECS busy even before cells finish streaming.
        for i in 0..<config.seedEntities {
            let entity = world.create()
            let x = Float(i % 128) * 0.5
            let z = Float(i / 128) * 0.5
            world.set(entity, Transform(translation: Float3(x, 0, z)))
            world.set(entity, LocalToWorld())
            world.set(entity, Velocity(linear: Float3(0.1, 0, 0.05)))
            world.set(entity, WorldPose(WorldPosition(x: Double(x), y: 0, z: Double(z))))
            world.set(entity, PartitionCoord(WorldPosition(x: Double(x), y: 0, z: Double(z)).cell(size: streamer.cellSize)))
        }
    }

    private func cameraPose() -> WorldPosition {
        var pose = WorldPosition.zero
        world.query(WorldPose.self, StreamingSource.self).chunks { chunk in
            let poses = chunk.read(WorldPose.self)
            if chunk.count > 0 {
                pose = poses[0].position
            }
        }
        return pose
    }
}
