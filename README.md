# Blackwatch Sparse Set ECS

Swift sparse-set ECS for a mixed game scene. `SparseSetWorld` stores each component type in a dense array and looks up entities through a sparse index. It implements the shared `Component` / `System` / `WorldBackend` surface in `ECSCore`.

## Layout

- `Sources/ECSCore` — entity handles, component protocol, world/system API, registry, game components, scene builder, and snapshot helpers
- `Sources/SparseSetECS` — sparse-set backend (`SparseSetWorld`)
- `Tests/ECSTests` — sparse-set tests for create/destroy, CRUD, iteration, spawn, structural changes, snapshots, and systems

## Tests

```bash
swift test -c release
```
