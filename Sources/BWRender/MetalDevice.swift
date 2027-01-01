#if canImport(Metal)
import Foundation
import Metal
import QuartzCore
import BWCore
import BWMath

/// Metal backend used on Apple platforms. Presentation is driven by a native Metal layer.
public final class MetalRenderDevice: RenderDevice, @unchecked Sendable {
    public let backendName = "metal"
    public private(set) var stats = RenderStats()

    public let device: MTLDevice
    public let queue: MTLCommandQueue
    public var layer: CAMetalLayer?
    public var clearColor = ClearColor.blackwatch

    private var drawable: CAMetalDrawable?
    private var commandBuffer: MTLCommandBuffer?

    public init?(layer: CAMetalLayer? = nil) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue()
        else { return nil }
        self.device = device
        self.queue = queue
        self.layer = layer
        if let layer {
            layer.device = device
            layer.pixelFormat = .bgra8Unorm_srgb
            layer.framebufferOnly = true
            layer.displaySyncEnabled = true
            if #available(macOS 14.0, iOS 17.0, *) {
                layer.maximumDrawableCount = 3
            }
        }
    }

    public func beginFrame() {
        stats.drawCalls = 0
        commandBuffer = queue.makeCommandBuffer()
        drawable = layer?.nextDrawable()
    }

    public func clear(_ color: ClearColor) {
        clearColor = color
        guard let commandBuffer, let drawable else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(
            red: Double(color.r),
            green: Double(color.g),
            blue: Double(color.b),
            alpha: Double(color.a)
        )
        let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass)
        encoder?.endEncoding()
        stats.drawCalls += 1
    }

    public func drawVisibleInstances(_ count: Int) {
        stats.visibleInstances = count
        if count > 0 {
            stats.drawCalls += 1
        }
    }

    public func endFrame() {
        if let drawable {
            commandBuffer?.present(drawable)
        }
        commandBuffer?.commit()
        commandBuffer = nil
        drawable = nil
    }
}
#endif
