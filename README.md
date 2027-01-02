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

Launch the confirmation demo. A macOS window opens on the play `World` with a perspective Metal view. WASD or arrow keys move the cyan player cube on the ground. Space or Q raises the player. Shift or E lowers the player. The camera follows in 3D. Orange wanderers, a green scout, crates, yellow sparks, and a floor grid show depth.

```bash
swift run -c release RoguePlay
```

Frame order is read input, `world.update(deltaTime:)`, then draw. `PlayerControlSystem` writes player `Velocity3` from the keyboard. Gameplay systems from `Sources/RogueECS/GameSystems.swift` run on the same world. `CameraFollowSystem` follows the player in 3D. The renderer draws meshes for living entities that have `Position3` and `MeshRef`. Assets, the window, and audio stay outside the world; meshes and materials store ids.

## Run

```bash
swift test -c release
swift build -c release
.build/release/RogueBench --entities 1000000 --warmup 2 --repeats 5 --out Benchmarks/results/rogue.json
```
