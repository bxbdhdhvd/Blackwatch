import BWCore
import Foundation

/// Parallel-for pool used by ECS queries, culling, and streaming.
public final class JobSystem: @unchecked Sendable {
    public let workerCount: Int
    private let queue: DispatchQueue

    public init(workerCount: Int = max(1, ProcessInfo.processInfo.activeProcessorCount - 1)) {
        self.workerCount = max(1, workerCount)
        self.queue = DispatchQueue(
            label: "blackwatch.jobs",
            qos: .userInteractive,
            attributes: .concurrent
        )
    }

    public static let shared = JobSystem()

    /// Runs `body` for every index in `0..<iterations`, split across workers.
    public func parallelFor(
        iterations: Int,
        minBatch: Int = 256,
        _ body: @Sendable (Int) -> Void
    ) {
        guard iterations > 0 else { return }
        if iterations <= minBatch || workerCount == 1 {
            for i in 0..<iterations { body(i) }
            return
        }

        let batches = min(workerCount, iterations)
        let batchSize = (iterations + batches - 1) / batches
        DispatchQueue.concurrentPerform(iterations: batches) { batch in
            let start = batch * batchSize
            let end = min(start + batchSize, iterations)
            var i = start
            while i < end {
                body(i)
                i += 1
            }
        }
    }

    /// Splits `count` items into contiguous ranges and invokes `body` on each range.
    public func parallelRanges(
        count: Int,
        minBatch: Int = 256,
        _ body: @Sendable (Range<Int>) -> Void
    ) {
        guard count > 0 else { return }
        if count <= minBatch || workerCount == 1 {
            body(0..<count)
            return
        }
        let batches = min(workerCount, count)
        let batchSize = (count + batches - 1) / batches
        DispatchQueue.concurrentPerform(iterations: batches) { batch in
            let start = batch * batchSize
            let end = min(start + batchSize, count)
            if start < end {
                body(start..<end)
            }
        }
    }

    public func async(_ work: @escaping @Sendable () -> Void) {
        queue.async(execute: work)
    }
}
