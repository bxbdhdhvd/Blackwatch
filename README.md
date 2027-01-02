# Blackwatch

Rogue ECS branch: a teaching `World` with `Entity`, `Component`, and `System`, sparse-set storage, and a 1,000,000-entity simulation bench.

## API sketch

```swift
struct Entity: Sendable {
    public let index: UInt32
    public var name: String
    public let version: UInt32
}

protocol Component: Sendable {}

protocol System {
    func update(world: inout World, deltaTime: Float)
}

// World owns entities, components, and systems.
world.spawn(name: "scout")
world.despawn(entity)
world.despawns(entities)
world.update(deltaTime: 1.0 / 60.0)
```

## Run

```bash
swift test -c release
swift build -c release
.build/release/RogueBench --world struct --entities 1000000 --warmup 2 --repeats 5 --out Benchmarks/results/rogue.json
.build/release/RogueBench --world class --entities 1000000 --warmup 2 --repeats 5 --out Benchmarks/results/rogue-class.json
```
