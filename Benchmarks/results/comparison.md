# Blackwatch ECS comparison

Large-scene benchmark of Sparse Set, Archetype, and Hybrid ECS backends.

- Entities: 1000000
- Generated: 2027-01-01T16:34:46Z
- Build: release (`swift build -c release`)
- macOS release build, machine arm64, Swift ECS comparison. GPU device is reported in each backend result. Each backend ran in its own process so memory samples are isolated.

## Headline winners

| Metric | Winner |
| --- | --- |
| Spawn scene | sparse-set |
| Single-component iteration | sparse-set |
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
| spawn_scene | 468.905 | 1751.210 | 553.830 |
| iterate_transform | 6.363 | 18.439 | 6.929 |
| iterate_movement | 14.794 | 27.810 | 34.488 |
| iterate_transform_velocity_renderable | 28.111 | 40.144 | 53.575 |
| random_get_transform | 25.983 | 26.061 | 21.190 |
| structural_changes | 85.256 | 232.142 | 110.731 |

## Memory (loaded scene)

Memory is sampled once per isolated process immediately after loading the scene, before warmup.

| Backend | RSS loaded | RSS delta | Phys footprint delta | Malloc delta |
| --- | ---: | ---: | ---: | ---: |
| sparse-set | 218710016 | 212811776 | 212910720 | 182193568 |
| archetype | 171442176 | 165543936 | 165626432 | 154154784 |
| hybrid | 227442688 | 221544448 | 221643392 | 196873648 |

## Storage (serialized snapshot)

| Backend | Bytes on disk | Serialize ms | Deserialize ms |
| --- | ---: | ---: | ---: |
| sparse-set | 98110012 | 792.328 | 497.563 |
| archetype | 98110012 | 712.729 | 1761.307 |
| hybrid | 98110012 | 799.647 | 619.490 |

Snapshot size uses one common binary format, so disk bytes measure scene content. Serialize/deserialize time measures how each backend walks and rebuilds storage.

## GPU / render prep

Metal device: Apple Paravirtual device. The ECS itself is CPU-side. GPU numbers are upload + a compute pass over packed Transform+Renderable instances.

| Backend | CPU pack ms | GPU upload ms | GPU compute ms | Instances |
| --- | ---: | ---: | ---: | ---: |
| sparse-set | 15.942 | 0.826 | 0.953 | 905000 |
| archetype | 15.553 | 0.936 | 1.230 | 905000 |
| hybrid | 30.834 | 0.835 | 1.009 | 905000 |

Unified-memory shared buffer; upload is a CPU memcpy into the Metal buffer. Device is Apple Paravirtual device.

## Interpretation

On this 1000000-entity mixed scene:

- Spawn winner: sparse-set. Structural-change winner: sparse-set. Sparse-set storage avoids archetype moves; archetype add/remove copies an entity into another table.
- Single-component iteration winner: sparse-set. Movement-system winner: sparse-set. Three-component winner: sparse-set.
- Memory winner (malloc delta): archetype. Contiguous archetype columns avoid a sparse index per component type.
- Serialize winner: archetype. Deserialize winner: sparse-set. Snapshot size: tie (common snapshot format).
- CPU render-pack winner: archetype. Hybrid pays extra sparse lookups while gathering Transform+Renderable.

Sparse Set iterates a dense array for one component and probes other sets for joins. Archetype stores matching entities in contiguous columns and pays for structural moves. Hybrid keeps sparse-set storage and caches query membership, then still looks up each cached entity in the component pools.

## Measurement limits

- GPU: the ECS is CPU-side. This VM exposes an Apple Paravirtual Metal device with unified memory. Reported GPU times are a shared-buffer memcpy plus a trivial compute kernel over packed instances, not a full render pass. Upload/compute differences across backends are small because they consume the already packed array. The backend-sensitive GPU-adjacent cost is CPU render packing.
- Numbers are from one Apple Silicon macOS VM in release mode. They compare these three Swift implementations, not a fully tuned production engine.
- Random-get times are close; treat that metric as near-parity unless a later run separates them.

Raw per-backend JSON is in this directory.
