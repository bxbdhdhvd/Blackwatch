# Blackwatch architecture

Blackwatch is a photorealistic engine with a 120 Hz frame budget of **8.33 ms**. Every subsystem is built around that budget: no hidden allocations on the hot path, data-oriented storage, overlapped CPU/GPU work, and world streaming that keeps simulation sets bounded no matter how large the authored world is.

## Design constraints

- **Pure Swift** engine core. Platform and GPU backends call native APIs through Swift overlays (`Metal`, `AppKit`/`UIKit`, later `Vulkan` via a C ABI module).
- **Native presentation**. Display links and swapchains come from the OS, not a third-party windowing layer.
- **Huge worlds**. Simulation uses local `Float32` poses plus `Float64` world coordinates, a floating origin, and streamed cells.
- **Stable 120 FPS**. Work is staged, measured, and dropped or deferred before it can hitch the frame.

## Frame budget (120 Hz)

| Stage | Budget | Notes |
| --- | --- | --- |
| Input and platform | 0.3 ms | Event pump, controller sampling |
| Streaming ingest | 0.4 ms | Apply loaded cells; IO stays off-thread |
| Fixed simulation | 1.5 ms | Physics, gameplay systems, 60 or 120 Hz |
| Variable update | 1.0 ms | Animation, cameras, VFX spawn |
| Culling and extract | 0.8 ms | Partition + frustum + occlusion lists |
| Render submit | 1.8 ms | Command encoding, bindless sets |
| GPU frame | ≤ 7.5 ms | Overlapped with the next CPU frame |
| Slack | remainder | Absorbs OS jitter before present |

The CPU never waits on the GPU except at swapchain acquire. Triple buffering keeps 120 Hz present even when a GPU frame slightly exceeds 8.33 ms.

## System map

```
Platform (window, input, clocks, audio device)
    │
    ▼
Engine loop ── Frame pacer (120 Hz) ── Job system
    │
    ├── Asset / IO threads ── virtual texturing, mesh streaming
    ├── World streaming ── cells, floating origin, persistence
    ├── ECS scheduler ── gameplay, animation, physics, AI
    ├── Extract ── visible instances, lights, probes
    └── Renderer ── frame graph ── Metal / Vulkan swapchain
```

### 1. Platform

Owns process lifetime, windows, high-resolution clocks, input devices, and the audio hardware session.

- Apple: `AppKit`/`UIKit`, `GameController`, `CoreAudio`/`AVAudioEngine`, `CADisplayLink` or `CAMetalDisplayLink`
- Windows: Win32, XInput, WASAPI, DXGI
- Linux: Wayland, evdev, PipeWire
- Android: `ANativeWindow`, AAudio

`BWPlatform` exposes protocols so the engine loop never imports a windowing toolkit directly.

### 2. Jobs and memory

A worker pool runs `parallelFor` over entity chunks and streaming jobs. Frame arenas reset every tick so transient arrays do not fragment the heap. Component columns use aligned raw storage; Swift ARC is kept off the iteration path.

### 3. ECS

The ECS is the simulation database.

- **Entities** are generational 32-bit indices. Destroyed slots recycle.
- **Archetypes** store each unique component set as SoA columns. Iteration walks contiguous arrays.
- **Queries** match required / optional / excluded sets and cache archetype lists.
- **Commands** defer spawn, destroy, insert, and remove until a sync point.
- **Scheduler** runs systems in stages. Systems declare read/write sets so independent work can run in parallel.
- **Resources** are world singletons (time, input, renderer extract).
- **Change ticks** let the renderer and streaming layers skip unchanged data.

Huge-world scale comes from keeping live entity counts proportional to streamed cells, not authored world size. A 100 km map can contain millions of authored instances while the live ECS holds only the active neighborhood.

### 4. World streaming

The world is divided into cells (default 256 m). Each cell has a coordinate, resident state, and a list of entities.

- Camera (or interest) sources request a radius of cells.
- Load jobs deserialize cell payloads off-thread.
- The main thread instantiates entities into the ECS within a per-frame spawn budget.
- Unload destroys or hibernates entities and returns column memory.
- A **floating origin** recenters local `Float32` transforms when the camera travels far from zero, while `WorldPosition` (`Float64`) remains the authoritative pose.

Spatial queries use a cell hash first, then a local broadphase. This keeps neighbor searches O(local density).

### 5. Scene and transforms

Local `Transform` components form a parent/child hierarchy. A transform system writes `LocalToWorld` matrices. Rendering and physics read `LocalToWorld` plus optional `WorldPosition` for large-world placement.

### 6. Assets

Assets are content-addressed and streamed:

- Meshlets / clustered geometry for GPU-driven draws
- Virtual texturing with sparse residency
- Animation clips and skeletons
- Material graphs compiled to backend pipelines
- Audio banks

IO, decompress, and GPU upload run on dedicated queues with priority: visible > predicted > background.

### 7. Renderer (photoreal path)

The renderer is a frame graph over a native backend.

1. Depth prepass / visbuffer
2. Shadow maps (virtual shadow maps or cascaded, per platform capability)
3. GPU-driven culling and meshlet raster or mesh shaders
4. Clustered lighting
5. Diffuse GI (irradiance probes / DDGI) and specular probes
6. Screen-space reflections and contact shadows
7. Transparency and particles
8. Temporal AA + upscale (MetalFX on Apple, equivalent elsewhere)
9. HDR tonemap (ACES) and UI composite

Bindless resource heaps, persistent mapped instance buffers, and triple-buffered extracts keep the 120 Hz submit path stable. Photoreal materials use a metallic-roughness PBR model with clearcoat, anisotropy, and subsurface approximations where the budget allows.

### 8. Physics, animation, audio

- Physics broadphase is partition-aware. Dynamic bodies far from interest sources sleep or unload with their cell.
- Animation samples compressed clips into SoA pose buffers, then writes joint palettes for skinning.
- Audio uses the native mixer, with cell-based emitter culling.

### 9. Tools

An editor is a separate process that speaks the same ECS and asset formats. Play-in-editor runs the 120 Hz loop in a hosted viewport.

## Cross-platform native backends

| Concern | Apple | Portable native |
| --- | --- | --- |
| GPU | Metal | Vulkan |
| Window / present | AppKit, UIKit, CAMetalLayer | Win32+DXGI, Wayland, ANativeWindow |
| Input | GameController, AppKit events | XInput, evdev, Android input |
| Audio | AVAudioEngine | WASAPI, PipeWire, AAudio |
| Jobs | Engine thread pool | Same Swift pool |

The simulation, ECS, world, and asset layers do not change per platform.

## Scalability rules

1. Never iterate the full authored world. Iterate loaded cells.
2. Never store large-world positions in `Float32`.
3. Never mutate archetypes while a query is iterating; use `Commands`.
4. Keep hot components trivial (`BitwiseCopyable`) so columns relocate with copies.
5. Cap per-frame streaming instantiations and GPU uploads.
6. Measure every stage against the 8.33 ms budget and shed background work first.

## Current implementation status

Implemented in this tree:

- Core timing, jobs, memory arenas
- Full archetype ECS with queries, commands, resources, change ticks, hierarchy helpers, and a staged scheduler
- World partitions, spatial hashing, streaming, floating origin
- Headless and Apple platform hosts
- Metal device bootstrap and a 120 Hz present loop
- Benchmarks and tests for ECS correctness and iteration cost

Still ahead: full PBR frame graph, physics, animation compression, virtual texturing, and non-Apple window/GPU backends behind the existing protocols.
