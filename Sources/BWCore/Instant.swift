#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// Monotonic high-resolution timestamp used by the frame pacer and profilers.
public struct Instant: Sendable, Comparable, Hashable {
    public var nanoseconds: UInt64

    public init(nanoseconds: UInt64) {
        self.nanoseconds = nanoseconds
    }

    public static func now() -> Instant {
        var ts = timespec()
        clock_gettime(CLOCK_MONOTONIC, &ts)
        let nanos = UInt64(ts.tv_sec) * 1_000_000_000 &+ UInt64(ts.tv_nsec)
        return Instant(nanoseconds: nanos)
    }

    public static func < (lhs: Instant, rhs: Instant) -> Bool {
        lhs.nanoseconds < rhs.nanoseconds
    }

    public func seconds(until other: Instant) -> Double {
        Double(other.nanoseconds &- nanoseconds) / 1_000_000_000
    }

    public func milliseconds(until other: Instant) -> Double {
        Double(other.nanoseconds &- nanoseconds) / 1_000_000
    }
}

/// 120 Hz frame constants and helpers.
public enum FrameBudget {
    public static let hz120: Double = 120
    public static let dt120: Double = 1.0 / 120.0
    public static let nanoseconds120: UInt64 = 8_333_333

    public static func durationNanoseconds(hz: Double) -> UInt64 {
        UInt64((1_000_000_000.0 / hz).rounded())
    }
}
