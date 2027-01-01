import BWCore
import BWMath

public struct ClearColor: Sendable {
    public var r: Float
    public var g: Float
    public var b: Float
    public var a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public static let blackwatch = ClearColor(r: 0.02, g: 0.03, b: 0.05, a: 1)
}

public struct RenderStats: Sendable {
    public var drawCalls: Int = 0
    public var visibleInstances: Int = 0
    public var gpuMilliseconds: Double = 0

    public init() {}
}

/// Native GPU backend. Apple uses Metal; other platforms implement the same protocol with Vulkan.
public protocol RenderDevice: AnyObject {
    var backendName: String { get }
    func beginFrame()
    func clear(_ color: ClearColor)
    func drawVisibleInstances(_ count: Int)
    func endFrame()
    var stats: RenderStats { get }
}

/// Offline device used by headless runs and tests.
public final class NullRenderDevice: RenderDevice, @unchecked Sendable {
    public let backendName = "null"
    public private(set) var stats = RenderStats()

    public init() {}

    public func beginFrame() {
        stats.drawCalls = 0
    }

    public func clear(_ color: ClearColor) {
        _ = color
    }

    public func drawVisibleInstances(_ count: Int) {
        stats.visibleInstances = count
        stats.drawCalls += count > 0 ? 1 : 0
    }

    public func endFrame() {}
}
