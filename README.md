# Blackwatch

Swift ECS comparison for a large game scene. Three backends share the same `Component` / `System` surface:

| Backend | Module | Storage |
| --- | --- | --- |
| Sparse Set | `SparseSetECS` | Dense component arrays + sparse entity lookup |
| Archetype | `ArchetypeECS` | Entities grouped by component combination |
| Hybrid | `HybridECS` | Sparse sets + cached queries |
| Dictionary Scene | `DictionaryScene` | `[Entity: [any Component]]` plus `System.update(scene:deltaTime:)` |

## Layout

- `Sources/ECSCore` — shared API, scene components, snapshot, memory/GPU helpers
- `Sources/SparseSetECS`, `Sources/ArchetypeECS`, `Sources/HybridECS` — independent backends
- `Sources/DictionaryScene` — user-facing `Scene` class, `PositionComponent` / `VelocityComponent`, `MovementSystem`
- `Sources/ECSBench` — release benchmark driver for the three backends
- `Sources/SceneBench` — release benchmark for dictionary `Scene` (see `Benchmarks/results/dictionary-scene.json`)
- `Tests/ECSTests` — agreement tests across backends
- `Benchmarks/results` — raw JSON and the comparison summary

## Tests

```bash
swift test -c release
```

## Benchmarks

```bash
swift build -c release
.build/release/ECSBench --backend all --entities 500000 --warmup 2 --repeats 5 --out Benchmarks/results
```

Or:

```bash
Scripts/run-benchmarks.sh 500000
```

Each backend can also run alone, for example `--backend archetype`.

Dictionary scene (same 1M mixed roles, separate harness):

```bash
.build/release/SceneBench --entities 1000000 --warmup 1 --repeats 3 --out Benchmarks/results
```

The large-scene workload uses a mixed population of static props, NPCs, projectiles, debris, and logic entities with Transform, Velocity, Health, Team, Renderable, AIState, PhysicsBody, and Lifetime. It measures spawn, single-component iteration, multi-component systems, Health/AI/physics mutation, lifetime countdown, lifetime expiry despawn, random gets, structural changes, resident/allocated memory, snapshot size and serialize time, CPU render packing, and a Metal upload/compute pass over the packed instances.

See `Benchmarks/results/comparison.md` for the latest numbers.
