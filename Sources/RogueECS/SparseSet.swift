/// Type-erased sparse-set pool. `World` keeps one of these per component type.
protocol AnyComponentPool: AnyObject {
    func remove(entity index: UInt32)
    func removeAll()
    func clone() -> AnyComponentPool
    var count: Int { get }
}

/// Sparse set for one component type.
///
/// Three arrays work together:
/// - `sparse[entityIndex]` is the dense slot, or `-1` when the entity has no component.
/// - `entities[dense]` is the entity index that owns `dense[dense]`.
/// - `dense[dense]` is the packed component value.
///
/// Lookup is O(1) through `sparse`. Iteration walks `dense`, which is
/// compact, so a system that touches every Position does not skip holes.
///
/// The pool is a class so `add` and `remove` mutate arrays in place.
/// A struct pool copied out of the world's dictionary would share buffers
/// and then copy every array on the next write, which turns a million
/// inserts into quadratic work.
final class ComponentPool<T: Component>: AnyComponentPool {
    var dense: ContiguousArray<T> = []
    var entities: ContiguousArray<UInt32> = []
    var sparse: ContiguousArray<Int32> = []

    var count: Int { dense.count }

    init() {}

    init(dense: ContiguousArray<T>, entities: ContiguousArray<UInt32>, sparse: ContiguousArray<Int32>) {
        self.dense = dense
        self.entities = entities
        self.sparse = sparse
    }

    func clone() -> AnyComponentPool {
        ComponentPool(dense: dense, entities: entities, sparse: sparse)
    }

    @inline(__always)
    func ensureSparse(_ index: UInt32) {
        let needed = Int(index) + 1
        if sparse.count < needed {
            sparse.append(contentsOf: repeatElement(Int32(-1), count: needed - sparse.count))
        }
    }

    @inline(__always)
    func contains(_ index: UInt32) -> Bool {
        let i = Int(index)
        return i < sparse.count && sparse[i] >= 0
    }

    @inline(__always)
    func denseIndex(_ index: UInt32) -> Int? {
        let i = Int(index)
        guard i < sparse.count else { return nil }
        let d = sparse[i]
        return d >= 0 ? Int(d) : nil
    }

    func insert(_ value: T, entity index: UInt32) {
        ensureSparse(index)
        if let d = denseIndex(index) {
            dense[d] = value
            return
        }
        sparse[Int(index)] = Int32(dense.count)
        dense.append(value)
        entities.append(index)
    }

    func remove(entity index: UInt32) {
        guard let d = denseIndex(index) else { return }
        let last = dense.count - 1
        if d != last {
            dense[d] = dense[last]
            let moved = entities[last]
            entities[d] = moved
            sparse[Int(moved)] = Int32(d)
        }
        dense.removeLast()
        entities.removeLast()
        sparse[Int(index)] = -1
    }

    func removeAll() {
        dense.removeAll(keepingCapacity: true)
        entities.removeAll(keepingCapacity: true)
        for i in sparse.indices {
            sparse[i] = -1
        }
    }

    func value(entity index: UInt32) -> T? {
        guard let d = denseIndex(index) else { return nil }
        return dense[d]
    }
}
