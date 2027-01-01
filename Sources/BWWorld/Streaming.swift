import BWCore
import BWMath
import BWECS

public enum CellState: Sendable {
    case unloaded
    case loading
    case resident
    case unloading
}

public struct StreamedCell: Sendable {
    public var coord: CellCoord
    public var state: CellState
    public var entities: [Entity]

    public init(coord: CellCoord, state: CellState = .unloaded, entities: [Entity] = []) {
        self.coord = coord
        self.state = state
        self.entities = entities
    }
}

/// Payload used to instantiate a cell. Real builds replace the stub generator with deserialized assets.
public struct CellPayload: Sendable {
    public var coord: CellCoord
    public var instances: [CellInstance]

    public init(coord: CellCoord, instances: [CellInstance]) {
        self.coord = coord
        self.instances = instances
    }
}

public struct CellInstance: Sendable {
    public var local: Transform
    public var world: WorldPosition
    public var name: String

    public init(local: Transform, world: WorldPosition, name: String) {
        self.local = local
        self.world = world
        self.name = name
    }
}

public protocol CellProvider: Sendable {
    func payload(for coord: CellCoord, cellSize: Double) -> CellPayload
}

/// Deterministic procedural provider used by the demo and tests.
public struct GridCellProvider: CellProvider {
    public var instancesPerCell: Int

    public init(instancesPerCell: Int = 8) {
        self.instancesPerCell = instancesPerCell
    }

    public func payload(for coord: CellCoord, cellSize: Double) -> CellPayload {
        var instances: [CellInstance] = []
        instances.reserveCapacity(instancesPerCell)
        let origin = WorldPosition(
            x: Double(coord.x) * cellSize,
            y: Double(coord.y) * cellSize,
            z: Double(coord.z) * cellSize
        )
        for i in 0..<instancesPerCell {
            let ox = Double((i * 37) % 97) / 97.0 * cellSize
            let oy = Double((i * 17) % 89) / 89.0 * 8.0
            let oz = Double((i * 53) % 83) / 83.0 * cellSize
            let world = WorldPosition(x: origin.x + ox, y: origin.y + oy, z: origin.z + oz)
            instances.append(
                CellInstance(
                    local: Transform(translation: Float3(Float(ox), Float(oy), Float(oz))),
                    world: world,
                    name: "cell(\(coord.x),\(coord.y),\(coord.z))#\(i)"
                )
            )
        }
        return CellPayload(coord: coord, instances: instances)
    }
}

/// Keeps a neighborhood of cells resident around interest sources.
public final class WorldStreamer: @unchecked Sendable {
    public let cellSize: Double
    public var spawnBudgetPerFrame: Int
    public private(set) var cells: [CellCoord: StreamedCell] = [:]
    public private(set) var spatial = SpatialIndex()

    private let provider: any CellProvider
    private var pendingLoads: [CellPayload] = []

    public init(
        cellSize: Double = 256,
        spawnBudgetPerFrame: Int = 256,
        provider: any CellProvider = GridCellProvider()
    ) {
        self.cellSize = cellSize
        self.spawnBudgetPerFrame = spawnBudgetPerFrame
        self.provider = provider
    }

    public var residentCellCount: Int {
        cells.values.filter { $0.state == .resident }.count
    }

    public func update(world: World, origin: WorldPosition) {
        var desired: [CellCoord: Int32] = [:]
        world.query(WorldPose.self, StreamingSource.self).chunks { chunk in
            let poses = chunk.read(WorldPose.self)
            let sources = chunk.read(StreamingSource.self)
            for i in 0..<chunk.count {
                let center = poses[i].position.cell(size: cellSize)
                let radius = sources[i].radiusCells
                let r = Int(radius)
                for z in -r...r {
                    for y in -r...r {
                        for x in -r...r {
                            let coord = CellCoord(
                                x: center.x + Int32(x),
                                y: center.y + Int32(y),
                                z: center.z + Int32(z)
                            )
                            desired[coord] = radius
                        }
                    }
                }
            }
        }

        if desired.isEmpty {
            let center = origin.cell(size: cellSize)
            desired[center] = 1
        }

        for coord in desired.keys where cells[coord] == nil || cells[coord]?.state == .unloaded {
            cells[coord] = StreamedCell(coord: coord, state: .loading)
            pendingLoads.append(provider.payload(for: coord, cellSize: cellSize))
        }

        ingest(world: world, origin: origin)

        let resident = Array(cells.keys)
        for coord in resident {
            if desired[coord] == nil, cells[coord]?.state == .resident {
                unload(coord, world: world)
            }
        }

        spatial.rebuild(from: world)
    }

    private func ingest(world: World, origin: WorldPosition) {
        var spawned = 0
        var remaining: [CellPayload] = []
        for payload in pendingLoads {
            if spawned >= spawnBudgetPerFrame {
                remaining.append(payload)
                continue
            }
            var entities: [Entity] = []
            for instance in payload.instances {
                if spawned >= spawnBudgetPerFrame {
                    remaining.append(
                        CellPayload(
                            coord: payload.coord,
                            instances: Array(payload.instances.suffix(payload.instances.count - entities.count))
                        )
                    )
                    break
                }
                let entity = world.create()
                var local = instance.local
                local.translation = instance.world.localPosition(origin: origin)
                world.set(entity, local)
                world.set(entity, LocalToWorld(matrix: local.matrix))
                world.set(entity, WorldPose(instance.world))
                world.set(entity, PartitionCoord(payload.coord))
                world.set(entity, Name(instance.name))
                entities.append(entity)
                spawned += 1
            }
            if entities.count == payload.instances.count {
                cells[payload.coord] = StreamedCell(coord: payload.coord, state: .resident, entities: entities)
            } else {
                var cell = cells[payload.coord] ?? StreamedCell(coord: payload.coord, state: .loading)
                cell.entities.append(contentsOf: entities)
                cell.state = .loading
                cells[payload.coord] = cell
            }
        }
        pendingLoads = remaining
    }

    private func unload(_ coord: CellCoord, world: World) {
        guard var cell = cells[coord] else { return }
        cell.state = .unloading
        for entity in cell.entities where world.isAlive(entity) {
            world.destroy(entity)
        }
        cell.entities.removeAll()
        cell.state = .unloaded
        cells[coord] = cell
    }
}
