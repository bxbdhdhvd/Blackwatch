import ECSCore

/// Dictionary storage: each entity holds an existential component array.
public final class Scene {
    private var components: [Entity: [any Component]] = [:]
    private var systems: [any System] = []
    public private(set) var entities: [Entity] = []

    private var generations: [UInt32] = []
    private var alive: [UInt8] = []
    private var freeList: [UInt32] = []

    public init() {}

    public var entityCount: Int {
        alive.reduce(0) { $0 + Int($1) }
    }

    public func addSystem(_ system: any System) {
        systems.append(system)
    }

    public func update(deltaTime: Float) {
        for system in systems {
            system.update(scene: self, deltaTime: deltaTime)
        }
    }

    // MARK: - Entities

    public func createEntity() -> Entity {
        if let index = freeList.popLast() {
            alive[Int(index)] = 1
            let entity = Entity(index: index, generation: generations[Int(index)])
            entities.append(entity)
            return entity
        }
        let index = UInt32(generations.count)
        generations.append(1)
        alive.append(1)
        let entity = Entity(index: index, generation: 1)
        entities.append(entity)
        return entity
    }

    public func destroyEntity(_ entity: Entity) {
        guard isAlive(entity) else { return }
        let slot = Int(entity.index)
        generations[slot] &+= 1
        if generations[slot] == 0 { generations[slot] = 1 }
        alive[slot] = 0
        freeList.append(entity.index)
        components[entity] = nil
        components.removeValue(forKey: entity)
        entities.removeAll { $0.index == entity.index && $0.generation == entity.generation }
    }

    public func isAlive(_ entity: Entity) -> Bool {
        let slot = Int(entity.index)
        guard slot < generations.count else { return false }
        return alive[slot] == 1 && generations[slot] == entity.generation
    }

    // MARK: - Components

    public func add<C: Component>(_ component: C, to entity: Entity) {
        precondition(isAlive(entity))
        var bucket = components[entity] ?? []
        if let existing = bucket.firstIndex(where: { $0 is C }) {
            bucket[existing] = component
        } else {
            bucket.append(component)
        }
        components[entity] = bucket
    }

    public func remove<C: Component>(_ type: C.Type, from entity: Entity) {
        guard var bucket = components[entity] else { return }
        bucket.removeAll { $0 is C }
        if bucket.isEmpty {
            components.removeValue(forKey: entity)
        } else {
            components[entity] = bucket
        }
    }

    public func has<C: Component>(_ type: C.Type, entity: Entity) -> Bool {
        components[entity]?.contains(where: { $0 is C }) ?? false
    }

    public func get<C: Component>(_ type: C.Type, for entity: Entity) -> C? {
        guard isAlive(entity), let bucket = components[entity] else { return nil }
        for entry in bucket {
            if let match = entry as? C { return match }
        }
        return nil
    }

    public func update<C: Component>(_ type: C.Type, for entity: Entity, _ body: (inout C) -> Void) {
        guard isAlive(entity), var bucket = components[entity] else { return }
        for index in bucket.indices {
            if var match = bucket[index] as? C {
                body(&match)
                bucket[index] = match
                components[entity] = bucket
                return
            }
        }
    }

    public func entitiesHaving<C: Component>(_ type: C.Type) -> [Entity] {
        entities.filter { entity in
            isAlive(entity) && has(type, entity: entity)
        }
    }
}