# Blackwatch ECS comparison

Large-scene benchmark of Sparse Set, Archetype, and Hybrid ECS backends.

- Entities: 1000000
- Generated: 2027-01-01T17:05:09Z
- Build: release (`swift build -c release`)
- macOS release build, machine arm64, Swift ECS comparison. GPU device is reported in each backend result. Each backend ran in its own process so memory samples are isolated.

## Headline winners

| Metric | Winner |
| --- | --- |
| Spawn scene | sparse-set |
| Single-component iteration | hybrid |
| Movement system (Transform+Velocity) | sparse-set |
| Three-component iteration | sparse-set |
| Health mutation | hybrid |
| AI mutation | hybrid |
| Physics mutation | sparse-set |
| Lifetime countdown | hybrid |
| Lifetime expiry despawn | archetype |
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
| spawn_scene | 480.376 | 1772.167 | 562.735 |
| iterate_transform | 7.607 | 16.920 | 6.352 |
| iterate_movement | 15.749 | 27.112 | 33.499 |
| iterate_transform_velocity_renderable | 33.210 | 39.761 | 47.099 |
| health_mutation | 2.541 | 5.956 | 2.503 |
| ai_mutation | 1.945 | 4.434 | 1.904 |
| physics_mutation | 3.488 | 6.354 | 8.172 |
| lifetime_countdown | 1.180 | 2.513 | 1.040 |
| lifetime_expiry | 30.852 | 20.240 | 33.491 |
| random_get_transform | 24.658 | 27.330 | 23.724 |
| structural_changes | 97.278 | 226.002 | 106.476 |

## Memory (loaded scene)

Memory is sampled once per isolated process immediately after loading the scene, before warmup.

| Backend | RSS loaded | RSS delta | Phys footprint delta | Malloc delta |
| --- | ---: | ---: | ---: | ---: |
| sparse-set | 218759168 | 212860928 | 212943488 | 182193568 |
| archetype | 171343872 | 165445632 | 165544512 | 154154720 |
| hybrid | 227344384 | 221446144 | 221545088 | 196873648 |

## Storage (serialized snapshot)

| Backend | Bytes on disk | Serialize ms | Deserialize ms |
| --- | ---: | ---: | ---: |
| sparse-set | 95822192 | 831.328 | 545.318 |
| archetype | 95822192 | 709.278 | 1829.255 |
| hybrid | 95822192 | 773.053 | 614.346 |

Snapshot size uses one common binary format, so disk bytes measure scene content. Serialize/deserialize time measures how each backend walks and rebuilds storage.

## GPU / render prep

Metal device: Apple Paravirtual device. The ECS itself is CPU-side. GPU numbers are upload + a compute pass over packed Transform+Renderable instances.

| Backend | CPU pack ms | GPU upload ms | GPU compute ms | Instances |
| --- | ---: | ---: | ---: | ---: |
| sparse-set | 16.808 | 0.862 | 1.175 | 883042 |
| archetype | 14.914 | 0.818 | 0.951 | 883042 |
| hybrid | 34.292 | 0.874 | 1.158 | 883042 |

Unified-memory shared buffer; upload is a CPU memcpy into the Metal buffer. Device is Apple Paravirtual device.

## Interpretation

On this 1000000-entity mixed scene:

- Spawn winner: sparse-set. Structural-change winner: sparse-set. Sparse-set storage avoids archetype moves; archetype add/remove copies an entity into another table.
- Single-component iteration winner: hybrid. Movement-system winner: sparse-set. Three-component winner: sparse-set.
- Health winner: hybrid. AI winner: hybrid. Physics winner: sparse-set. Lifetime countdown winner: hybrid. Lifetime expiry winner: archetype.
- Memory winner (malloc delta): archetype. Contiguous archetype columns avoid a sparse index per component type.
- Serialize winner: archetype. Deserialize winner: sparse-set. Snapshot size: tie (common snapshot format).
- CPU render-pack winner: archetype. Hybrid pays extra sparse lookups while gathering Transform+Renderable.

Sparse Set iterates a dense array for one component and probes other sets for joins. Archetype stores matching entities in contiguous columns and pays for structural moves. Hybrid keeps sparse-set storage and caches query membership, then still looks up each cached entity in the component pools.

## Measurement limits

- GPU: the ECS is CPU-side. This VM exposes an Apple Paravirtual Metal device with unified memory. Reported GPU times are a shared-buffer memcpy plus a trivial compute kernel over packed instances, not a full render pass. Upload/compute differences across backends are small because they consume the already packed array. The backend-sensitive GPU-adjacent cost is CPU render packing.
- Numbers are from one Apple Silicon macOS VM in release mode. They compare these three Swift implementations, not a fully tuned production engine.
- Random-get times are close; treat that metric as near-parity unless a later run separates them.

Raw per-backend JSON is in this directory.
