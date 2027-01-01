import BWCore
import BWJobs

public enum SystemStage: Int, Sendable, CaseIterable, Comparable {
    case first = 0
    case preUpdate = 1
    case fixedUpdate = 2
    case update = 3
    case postUpdate = 4
    case extract = 5
    case last = 6

    public static func < (lhs: SystemStage, rhs: SystemStage) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct SystemAccess: Sendable {
    public var reads: [ObjectIdentifier]
    public var writes: [ObjectIdentifier]
    public var exclusive: Bool

    public init(
        reads: [ObjectIdentifier] = [],
        writes: [ObjectIdentifier] = [],
        exclusive: Bool = false
    ) {
        self.reads = reads
        self.writes = writes
        self.exclusive = exclusive
    }

    public static func rw(
        read: [any Component.Type] = [],
        write: [any Component.Type] = []
    ) -> SystemAccess {
        SystemAccess(
            reads: read.map { ObjectIdentifier($0) },
            writes: write.map { ObjectIdentifier($0) }
        )
    }

    public func conflicts(with other: SystemAccess) -> Bool {
        if exclusive || other.exclusive { return true }
        let writeSet = Set(writes)
        let otherWrite = Set(other.writes)
        if !writeSet.isDisjoint(with: other.reads) { return true }
        if !writeSet.isDisjoint(with: otherWrite) { return true }
        if !otherWrite.isDisjoint(with: reads) { return true }
        return false
    }
}

public struct SystemContext: @unchecked Sendable {
    public unowned let world: World
    public let dt: Float
    public let tick: UInt32
    public let commands: Commands

    public init(world: World, dt: Float, tick: UInt32, commands: Commands) {
        self.world = world
        self.dt = dt
        self.tick = tick
        self.commands = commands
    }
}

public protocol System: Sendable {
    var name: String { get }
    var stage: SystemStage { get }
    var access: SystemAccess { get }
    func update(_ context: SystemContext)
}

extension System {
    public var name: String { String(describing: Self.self) }
    public var stage: SystemStage { .update }
    public var access: SystemAccess { SystemAccess(exclusive: true) }
}

/// Runs systems by stage, batches non-conflicting work, then flushes deferred commands.
public final class Scheduler: @unchecked Sendable {
    private var systems: [any System] = []
    private let jobs: JobSystem

    public init(jobs: JobSystem = .shared) {
        self.jobs = jobs
    }

    public func add(_ system: any System) {
        systems.append(system)
    }

    public func run(world: World, dt: Float) {
        for stage in SystemStage.allCases {
            let batch = systems.filter { $0.stage == stage }
            guard !batch.isEmpty else { continue }
            runStage(batch, world: world, dt: dt)
        }
    }

    private func runStage(_ systems: [any System], world: World, dt: Float) {
        var remaining = systems
        while !remaining.isEmpty {
            var group: [any System] = []
            var next: [any System] = []
            for system in remaining {
                if group.contains(where: { $0.access.conflicts(with: system.access) }) {
                    next.append(system)
                } else {
                    group.append(system)
                }
            }

            var commandBuffers: [Commands] = []
            commandBuffers.reserveCapacity(group.count)
            for _ in group {
                commandBuffers.append(world.commands())
            }

            if group.count == 1 {
                let context = SystemContext(
                    world: world,
                    dt: dt,
                    tick: world.tick,
                    commands: commandBuffers[0]
                )
                group[0].update(context)
            } else {
                let boxes = group.indices.map { index in
                    SystemRunBox(
                        system: group[index],
                        context: SystemContext(
                            world: world,
                            dt: dt,
                            tick: world.tick,
                            commands: commandBuffers[index]
                        )
                    )
                }
                jobs.parallelFor(iterations: boxes.count, minBatch: 1) { index in
                    boxes[index].system.update(boxes[index].context)
                }
            }

            for commands in commandBuffers {
                commands.apply()
            }
            remaining = next
        }
    }
}

private struct SystemRunBox: @unchecked Sendable {
    let system: any System
    let context: SystemContext
}
