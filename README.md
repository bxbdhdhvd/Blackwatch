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

## Live window

Launch the confirmation demo. A macOS window opens on the play `World` with a third-person Metal view. Blocky R6-style avatars fight on a studded baseplate.

```bash
swift run -c release RoguePlay
```

Controls: WASD or arrows move, Space jumps, click or F punches. The camera follows behind the player. Enemy avatars chase, hit back, flash on damage, and despawn at 0 health. The HUD shows player health.

Frame order is read input, `world.update(deltaTime:)`, then draw. Movement, fight AI, combat, avatar posing, death, and camera follow are systems on the play `World`. Assets, the window, and audio stay outside the world; meshes and materials store ids.

## Run

```bash
swift test -c release
swift build -c release
.build/release/RogueBench --entities 1000000 --warmup 2 --repeats 5 --out Benchmarks/results/rogue.json
```
