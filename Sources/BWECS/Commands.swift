/// Type-erased component value owned by a command buffer.
struct ComponentBlob: @unchecked Sendable {
    let id: ComponentID
    let info: ComponentInfo
    let storage: UnsafeMutableRawPointer

    init(id: ComponentID, info: ComponentInfo, valueSrc: UnsafeRawPointer) {
        self.id = id
        self.info = info
        if info.isTag {
            self.storage = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)
        } else {
            self.storage = UnsafeMutableRawPointer.allocate(
                byteCount: max(info.size, 1),
                alignment: max(info.alignment, 1)
            )
            info.copyInitialize(storage, valueSrc)
        }
    }

    func destroy() {
        if !info.isTag {
            info.deinitialize(storage, 1)
        }
        storage.deallocate()
    }
}

enum CommandOp: @unchecked Sendable {
    case spawn([ComponentBlob])
    case destroy(Entity)
    case insert(Entity, ComponentBlob)
    case remove(Entity, ComponentID)
}

/// Records structural changes so queries can iterate without invalidating storage.
public final class Commands: @unchecked Sendable {
    unowned let world: World
    var ops: [CommandOp] = []

    init(world: World) {
        self.world = world
    }

    deinit {
        discard()
    }

    public func spawn(_ build: (SpawnBuilder) -> Void) {
        let builder = SpawnBuilder(world: world)
        build(builder)
        ops.append(.spawn(builder.blobs))
        builder.blobs.removeAll()
    }

    public func destroy(_ entity: Entity) {
        ops.append(.destroy(entity))
    }

    public func insert<T: Component>(_ entity: Entity, _ value: T) {
        ops.append(.insert(entity, world.makeBlob(value)))
    }

    public func remove<T: Component>(_ entity: Entity, _ type: T.Type = T.self) {
        let id = world.ensureID(type)
        ops.append(.remove(entity, id))
    }

    public func apply() {
        world.apply(ops)
        ops.removeAll(keepingCapacity: true)
    }

    func discard() {
        for op in ops {
            switch op {
            case .spawn(let blobs):
                blobs.forEach { $0.destroy() }
            case .insert(_, let blob):
                blob.destroy()
            case .destroy, .remove:
                break
            }
        }
        ops.removeAll()
    }
}

public final class SpawnBuilder: @unchecked Sendable {
    unowned let world: World
    var blobs: [ComponentBlob] = []

    init(world: World) {
        self.world = world
    }

    public func set<T: Component>(_ value: T) {
        blobs.append(world.makeBlob(value))
    }
}
