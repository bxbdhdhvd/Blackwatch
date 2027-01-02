# Blackwatch

Rogue ECS branch: a class `World` with `Entity`, `Component`, and `System`, sparse-set storage, and a 1,000,000-entity simulation bench.

## API sketch

```swift
struct Entity: Sendable {
    public let index: UInt32
    public var name: String
    public let version: UInt32
}

protocol Component: Sendable {}

protocol System {
    func update(world: World, deltaTime: Float)
}

// World owns entities, components, and systems.
let world = World()
world.spawn(name: "scout")
world.despawn(entity)
world.despawns(entities)
world.update(deltaTime: 1.0 / 60.0)
```

## Run

```bash
swift test -c release
swift build -c release
.build/release/RogueBench --entities 1000000 --warmup 2 --repeats 5 --out Benchmarks/results/rogue.json
```
