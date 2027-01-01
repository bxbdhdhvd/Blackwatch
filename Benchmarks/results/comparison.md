# Blackwatch ECS comparison

Large-scene benchmark of Sparse Set, Archetype, and Hybrid ECS backends.

- Entities: 1000000
- Generated: 2027-01-01T16:40:56Z
- Build: release (`swift build -c release`)
- macOS release build, machine arm64, Swift ECS comparison. GPU device is reported in each backend result. Each backend ran in its own process so memory samples are isolated.

## Headline winners

| Metric | Winner |
| --- | --- |
| Spawn scene | sparse-set |
| Single-component iteration | hybrid |
| Movement system (Transform+Velocity) | sparse-set |
| Three-component iteration | sparse-set |
| Random component get | hybrid |
| Structural changes | sparse-set |
| Scene malloc delta | archetype |
| Snapshot size | tie (common snapshot format) |
| Serialize snapshot | archetype |
| Deserialize snapshot | sparse-set |
| CPU render pack | archetype |

## CPU (median wall time)

| Operation | Sparse Set ms | Archetype ms | Hybrid ms |
| --- | ---: | ---: | ---: |
| spawn_scene | 477.275 | 1804.222 | 541.952 |
| iterate_transform | 7.892 | 17.037 | 6.522 |
| iterate_movement | 14.980 | 28.950 | 34.820 |
| iterate_transform_velocity_renderable | 30.903 | 42.431 | 47.034 |
| random_get_transform | 26.622 | 27.120 | 23.247 |
| structural_changes | 90.958 | 232.200 | 107.605 |

## Memory (loaded scene)

Memory is sampled once per isolated process immediately after loading the scene, before warmup.

| Backend | RSS loaded | RSS delta | Phys footprint delta | Malloc delta |
| --- | ---: | ---: | ---: | ---: |
| sparse-set | 218693632 | 212811776 | 212910720 | 182193568 |
| archetype | 171409408 | 165527552 | 165610048 | 154154848 |
| hybrid | 227409920 | 221528064 | 221627008 | 196873648 |

## Storage (serialized snapshot)

| Backend | Bytes on disk | Serialize ms | Deserialize ms |
| --- | ---: | ---: | ---: |
| sparse-set | 98110012 | 852.843 | 538.234 |
| archetype | 98110012 | 679.961 | 1791.773 |
| hybrid | 98110012 | 777.785 | 599.615 |

Snapshot size uses one common binary format, so disk bytes measure scene content. Serialize/deserialize time measures how each backend walks and rebuilds storage.

## GPU / render prep

Metal device: Apple Paravirtual device. The ECS itself is CPU-side. GPU numbers are upload + a compute pass over packed Transform+Renderable instances.

| Backend | CPU pack ms | GPU upload ms | GPU compute ms | Instances |
| --- | ---: | ---: | ---: | ---: |
| sparse-set | 15.706 | 0.974 | 1.653 | 905000 |
| archetype | 14.574 | 0.807 | 1.827 | 905000 |
| hybrid | 32.185 | 0.855 | 1.315 | 905000 |

Unified-memory shared buffer; upload is a CPU memcpy into the Metal buffer. Device is Apple Paravirtual device.

## Interpretation

On this 1000000-entity mixed scene:

- Spawn winner: sparse-set. Structural-change winner: sparse-set. Sparse-set storage avoids archetype moves; archetype add/remove copies an entity into another table.
- Single-component iteration winner: hybrid. Movement-system winner: sparse-set. Three-component winner: sparse-set.
- Memory winner (malloc delta): archetype. Contiguous archetype columns avoid a sparse index per component type.
- Serialize winner: archetype. Deserialize winner: sparse-set. Snapshot size: tie (common snapshot format).
- CPU render-pack winner: archetype. Hybrid pays extra sparse lookups while gathering Transform+Renderable.

Sparse Set iterates a dense array for one component and probes other sets for joins. Archetype stores matching entities in contiguous columns and pays for structural moves. Hybrid keeps sparse-set storage and caches query membership, then still looks up each cached entity in the component pools.

## Measurement limits

- GPU: the ECS is CPU-side. This VM exposes an Apple Paravirtual Metal device with unified memory. Reported GPU times are a shared-buffer memcpy plus a trivial compute kernel over packed instances, not a full render pass. Upload/compute differences across backends are small because they consume the already packed array. The backend-sensitive GPU-adjacent cost is CPU render packing.
- Numbers are from one Apple Silicon macOS VM in release mode. They compare these three Swift implementations, not a fully tuned production engine.
- Random-get times are close; treat that metric as near-parity unless a later run separates them.

Raw per-backend JSON is in this directory.
