# Blackwatch

Swift ECS comparison for a large game scene. Three backends share the same `Component` / `System` surface:

| Backend | Module | Storage |
| --- | --- | --- |
| Sparse Set | `SparseSetECS` | Dense component arrays + sparse entity lookup |
| Archetype | `ArchetypeECS` | Entities grouped by component combination |
| Hybrid | `HybridECS` | Sparse sets + cached queries |

## Layout

- `Sources/ECSCore` — shared API, scene components, snapshot, memory/GPU helpers
- `Sources/SparseSetECS`, `Sources/ArchetypeECS`, `Sources/HybridECS` — independent backends
- `Sources/ECSBench` — release benchmark driver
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

The large-scene workload uses a mixed population of static props, NPCs, projectiles, debris, and logic entities with Transform, Velocity, Health, Team, Renderable, AIState, PhysicsBody, and Lifetime. It measures spawn, single-component iteration, multi-component systems, Health/AI/physics mutation, lifetime countdown, lifetime expiry despawn, random gets, structural changes, resident/allocated memory, snapshot size and serialize time, CPU render packing, and a Metal upload/compute pass over the packed instances.

See `Benchmarks/results/comparison.md` for the latest numbers.
