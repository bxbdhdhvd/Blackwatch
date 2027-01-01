import BWCore

/// Heap block with explicit alignment, used by ECS columns and arenas.
public final class AlignedBuffer: @unchecked Sendable {
    public private(set) var pointer: UnsafeMutableRawPointer
    public private(set) var byteCount: Int
    public let alignment: Int

    public init(byteCount: Int, alignment: Int) {
        self.alignment = max(alignment, 16)
        self.byteCount = max(byteCount, self.alignment)
        self.pointer = UnsafeMutableRawPointer.allocate(
            byteCount: self.byteCount,
            alignment: self.alignment
        )
    }

    deinit {
        pointer.deallocate()
    }

    public func grow(to newByteCount: Int, copying usedBytes: Int) {
        precondition(newByteCount > byteCount)
        let next = UnsafeMutableRawPointer.allocate(byteCount: newByteCount, alignment: alignment)
        if usedBytes > 0 {
            next.copyMemory(from: pointer, byteCount: usedBytes)
        }
        pointer.deallocate()
        pointer = next
        byteCount = newByteCount
    }
}

/// Bump allocator reset once per frame for transient scratch memory.
public final class FrameArena: @unchecked Sendable {
    private var buffer: AlignedBuffer
    private var offset: Int = 0

    public init(capacityBytes: Int = 1 << 20) {
        self.buffer = AlignedBuffer(byteCount: capacityBytes, alignment: 16)
    }

    public func reset() {
        offset = 0
    }

    public func allocate(byteCount: Int, alignment: Int = 16) -> UnsafeMutableRawPointer {
        let aligned = (offset + alignment - 1) & ~(alignment - 1)
        let end = aligned + byteCount
        if end > buffer.byteCount {
            var grown = buffer.byteCount
            while grown < end { grown *= 2 }
            buffer.grow(to: grown, copying: offset)
        }
        offset = end
        return buffer.pointer.advanced(by: aligned)
    }

    public func allocate<T>(count: Int) -> UnsafeMutablePointer<T> {
        let raw = allocate(
            byteCount: MemoryLayout<T>.stride * count,
            alignment: MemoryLayout<T>.alignment
        )
        return raw.bindMemory(to: T.self, capacity: count)
    }
}
