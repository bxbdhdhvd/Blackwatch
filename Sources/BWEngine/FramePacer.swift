import BWCore
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Sleeps or spins to hold a stable target rate. Default is 120 Hz (8.33 ms).
public final class FramePacer: @unchecked Sendable {
    public let targetHz: Double
    public let frameNanoseconds: UInt64
    private var nextDeadline: Instant

    public init(targetHz: Double = FrameBudget.hz120) {
        self.targetHz = targetHz
        self.frameNanoseconds = FrameBudget.durationNanoseconds(hz: targetHz)
        self.nextDeadline = Instant.now()
    }

    public func beginFrame() -> Instant {
        Instant.now()
    }

    @discardableResult
    public func endFrame(start: Instant) -> Double {
        let now = Instant.now()
        nextDeadline = Instant(nanoseconds: nextDeadline.nanoseconds &+ frameNanoseconds)
        if now.nanoseconds > nextDeadline.nanoseconds &+ frameNanoseconds {
            // Drop the backlog after a hitch so the pacer does not spiral.
            nextDeadline = Instant(nanoseconds: now.nanoseconds &+ frameNanoseconds)
            return 0
        }
        if now < nextDeadline {
            sleep(until: nextDeadline)
        }
        return start.milliseconds(until: Instant.now())
    }

    private func sleep(until deadline: Instant) {
        while true {
            let now = Instant.now()
            if now >= deadline { return }
            let remaining = deadline.nanoseconds &- now.nanoseconds
            if remaining > 1_500_000 {
                var ts = timespec(
                    tv_sec: Int(remaining / 1_000_000_000),
                    tv_nsec: Int(remaining % 1_000_000_000)
                )
                nanosleep(&ts, nil)
            }
        }
    }
}
