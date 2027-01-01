#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum LogLevel: Int, Sendable, Comparable {
    case debug = 0
    case info = 1
    case warning = 2
    case error = 3

    public static func < (lhs: LogLevel, rhs: LogLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum Log: Sendable {
    nonisolated(unsafe) public static var minimumLevel: LogLevel = .info

    public static func debug(_ message: @autoclosure () -> String) {
        emit(.debug, message())
    }

    public static func info(_ message: @autoclosure () -> String) {
        emit(.info, message())
    }

    public static func warning(_ message: @autoclosure () -> String) {
        emit(.warning, message())
    }

    public static func error(_ message: @autoclosure () -> String) {
        emit(.error, message())
    }

    private static func emit(_ level: LogLevel, _ message: String) {
        guard level >= minimumLevel else { return }
        let tag: String
        switch level {
        case .debug: tag = "debug"
        case .info: tag = "info"
        case .warning: tag = "warn"
        case .error: tag = "error"
        }
        fputs("[\(tag)] \(message)\n", stderr)
    }
}
