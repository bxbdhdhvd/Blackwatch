import BWCore
import BWMath

public struct WindowConfig: Sendable {
    public var title: String
    public var width: Int
    public var height: Int
    public var targetHz: Double

    public init(title: String = "Blackwatch", width: Int = 1600, height: Int = 900, targetHz: Double = 120) {
        self.title = title
        self.width = width
        self.height = height
        self.targetHz = targetHz
    }
}

public struct InputState: Sendable {
    public var keysDown: Set<UInt16> = []
    public var mouseDelta: Float2 = .zero
    public var quitRequested: Bool = false

    public init() {}
}

public protocol PlatformHost: AnyObject {
    var input: InputState { get }
    var shouldClose: Bool { get }
    func pumpEvents()
}

/// Headless host for servers, tests, and CI.
public final class HeadlessHost: PlatformHost, @unchecked Sendable {
    public private(set) var input = InputState()
    public var shouldClose: Bool { input.quitRequested }
    public private(set) var pumpedFrames: Int = 0
    public var maxFrames: Int

    public init(maxFrames: Int = 120) {
        self.maxFrames = maxFrames
    }

    public func pumpEvents() {
        pumpedFrames += 1
        if pumpedFrames >= maxFrames {
            input.quitRequested = true
        }
    }

    public func requestQuit() {
        input.quitRequested = true
    }
}
