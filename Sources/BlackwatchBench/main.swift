import BWECS
import BWWorld
import BWJobs
import BWCore
import BWMath
import Foundation

@main
struct BlackwatchBench {
    static func main() {
        var entities = 100_000
        var frames = 240
        var args = Array(CommandLine.arguments.dropFirst())
        while let arg = args.first {
            args.removeFirst()
            switch arg {
            case "--entities":
                if let value = args.first, let parsed = Int(value) {
                    entities = parsed
                    args.removeFirst()
                }
            case "--frames":
                if let value = args.first, let parsed = Int(value) {
                    frames = parsed
                    args.removeFirst()
                }
            default:
                break
            }
        }

        let world = World()
        WorldRegistration.register(in: world)
        world.register(Velocity.self)

        for i in 0..<entities {
            let entity = world.create()
            world.set(entity, Transform(translation: Float3(Float(i % 512), 0, Float(i / 512))))
            world.set(entity, Velocity(linear: Float3(1, 0, 0.25)))
            world.set(entity, LocalToWorld())
        }

        let movement = MovementSystem()
        let transforms = TransformSystem()
        let scheduler = Scheduler()
        scheduler.add(movement)
        scheduler.add(transforms)

        // Warmup
        for _ in 0..<8 {
            world.beginFrame()
            scheduler.run(world: world, dt: 1 / 120)
        }

        var samples: [Double] = []
        samples.reserveCapacity(frames)
        for _ in 0..<frames {
            world.beginFrame()
            let start = Instant.now()
            scheduler.run(world: world, dt: 1 / 120)
            samples.append(start.milliseconds(until: Instant.now()))
        }

        samples.sort()
        let avg = samples.reduce(0, +) / Double(samples.count)
        let p95 = samples[Int(Double(samples.count - 1) * 0.95)]
        let budget = 1000.0 / 120.0
        print("Blackwatch ECS bench")
        print("entities=\(entities) frames=\(frames) archetypes=\(world.archetypeCount)")
        print(String(format: "avg=%.3fms p95=%.3fms budget120=%.3fms", avg, p95, budget))
        print(avg < budget ? "result=within-120hz-cpu-budget" : "result=over-budget")
    }
}
