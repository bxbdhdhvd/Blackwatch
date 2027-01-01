# Blackwatch

Photorealistic, data-oriented game engine written in Swift. The runtime targets a stable 120 Hz frame on native platform APIs (Metal on Apple platforms, with a backend protocol for Vulkan on Windows, Linux, and Android).

This repository currently ships the engine skeleton and a production-shaped Entity Component System designed for huge worlds: archetype storage, deferred structural changes, parallel queries, double-precision world coordinates, and cell streaming.

## Modules

| Module | Role |
| --- | --- |
| `BWCore` | Time, logging, handles, frame budgets |
| `BWMath` | SIMD math, double-precision world positions |
| `BWMemory` | Frame arenas and aligned component storage |
| `BWJobs` | Parallel-for job system |
| `BWECS` | Archetype ECS, queries, commands, scheduler |
| `BWWorld` | Partitions, streaming, floating origin, transforms |
| `BWPlatform` | Window, input, display timing |
| `BWRender` | Native GPU device and frame graph skeleton |
| `BWEngine` | 120 Hz main loop and subsystem orchestration |

See [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md) for the full system breakdown.

## Requirements

- Swift 6
- macOS 14+ for the Apple host and Metal backend
- Core modules (`BWCore` through `BWWorld`) are written to compile anywhere Swift 6 runs

## Build and test

```bash
swift build
swift test
swift run BlackwatchBench --entities 100000 --frames 240
swift run Blackwatch --headless --entities 50000 --frames 120
```

On macOS, omit `--headless` to open a Metal window paced at 120 Hz.

## ECS at a glance

```swift
let world = World()
let entity = world.create()
world.set(entity, Transform.identity)
world.set(entity, Velocity(linear: SIMD3(1, 0, 0)))

world.query(Transform.self, Velocity.self).chunks { chunk in
    let transforms = chunk.write(Transform.self)
    let velocities = chunk.read(Velocity.self)
    for i in 0..<chunk.count {
        transforms[i].translation += velocities[i].linear * dt
    }
}
```

Structural changes during iteration go through `Commands` and flush at scheduler sync points.
