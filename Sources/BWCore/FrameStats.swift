public struct FrameStats: Sendable {
    public var frameIndex: UInt64 = 0
    public var deltaSeconds: Double = FrameBudget.dt120
    public var cpuMilliseconds: Double = 0
    public var sleepMilliseconds: Double = 0
    public var droppedFrames: UInt64 = 0
    public var liveEntities: Int = 0

    public init() {}

    public var fps: Double {
        deltaSeconds > 0 ? 1.0 / deltaSeconds : 0
    }
}
