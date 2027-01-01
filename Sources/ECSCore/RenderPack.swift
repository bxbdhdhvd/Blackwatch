import Foundation
import Metal

/// GPU-facing instance record packed from Transform + Renderable.
public struct InstanceRecord: Sendable {
    public var px: Float
    public var py: Float
    public var pz: Float
    public var qx: Float
    public var qy: Float
    public var qz: Float
    public var qw: Float
    public var sx: Float
    public var sy: Float
    public var sz: Float
    public var meshId: UInt32
    public var materialId: UInt32
    public var flags: UInt32
    public var boundsRadius: Float

    public init() {
        px = 0; py = 0; pz = 0
        qx = 0; qy = 0; qz = 0; qw = 1
        sx = 1; sy = 1; sz = 1
        meshId = 0; materialId = 0; flags = 0; boundsRadius = 0
    }
}

public enum RenderPack {
    public static func packInstances<W: WorldBackend>(from world: W) -> [InstanceRecord] {
        var instances: [InstanceRecord] = []
        instances.reserveCapacity(world.entityCount)
        world.forEach(Transform.self, Renderable.self) { _, transform, renderable in
            var record = InstanceRecord()
            record.px = transform.px
            record.py = transform.py
            record.pz = transform.pz
            record.qx = transform.qx
            record.qy = transform.qy
            record.qz = transform.qz
            record.qw = transform.qw
            record.sx = transform.sx
            record.sy = transform.sy
            record.sz = transform.sz
            record.meshId = renderable.meshId
            record.materialId = renderable.materialId
            record.flags = renderable.flags
            record.boundsRadius = renderable.boundsRadius
            instances.append(record)
        }
        return instances
    }
}

public struct GPUTimings: Sendable, Codable {
    public var available: Bool
    public var deviceName: String
    public var instanceCount: Int
    public var uploadMilliseconds: Double
    public var computeMilliseconds: Double
    public var notes: String
}

public enum MetalRenderPath {
    private static let kernelSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct InstanceRecord {
        float px, py, pz;
        float qx, qy, qz, qw;
        float sx, sy, sz;
        uint meshId;
        uint materialId;
        uint flags;
        float boundsRadius;
    };
    kernel void integrate_instances(
        device InstanceRecord* instances [[buffer(0)]],
        constant float& dt [[buffer(1)]],
        uint id [[thread_position_in_grid]]
    ) {
        instances[id].py += -9.8f * dt * dt;
        instances[id].qw = instances[id].qw;
    }
    """

    public static func measure(instances: [InstanceRecord], repeats: Int = 5) -> GPUTimings {
        guard let device = MTLCreateSystemDefaultDevice() else {
            return GPUTimings(
                available: false,
                deviceName: "",
                instanceCount: instances.count,
                uploadMilliseconds: 0,
                computeMilliseconds: 0,
                notes: "MTLCreateSystemDefaultDevice returned nil; GPU path skipped."
            )
        }
        guard let queue = device.makeCommandQueue() else {
            return GPUTimings(
                available: false,
                deviceName: device.name,
                instanceCount: instances.count,
                uploadMilliseconds: 0,
                computeMilliseconds: 0,
                notes: "Metal command queue creation failed."
            )
        }

        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: kernelSource, options: nil)
        } catch {
            return GPUTimings(
                available: false,
                deviceName: device.name,
                instanceCount: instances.count,
                uploadMilliseconds: 0,
                computeMilliseconds: 0,
                notes: "Metal library compile failed: \(error)"
            )
        }
        guard let function = library.makeFunction(name: "integrate_instances"),
              let pipeline = try? device.makeComputePipelineState(function: function)
        else {
            return GPUTimings(
                available: false,
                deviceName: device.name,
                instanceCount: instances.count,
                uploadMilliseconds: 0,
                computeMilliseconds: 0,
                notes: "Metal compute pipeline creation failed."
            )
        }

        let byteCount = instances.count * MemoryLayout<InstanceRecord>.stride
        guard byteCount > 0, let buffer = device.makeBuffer(length: byteCount, options: .storageModeShared) else {
            return GPUTimings(
                available: false,
                deviceName: device.name,
                instanceCount: instances.count,
                uploadMilliseconds: 0,
                computeMilliseconds: 0,
                notes: "Metal buffer allocation failed."
            )
        }

        var uploadSamples: [Double] = []
        var computeSamples: [Double] = []
        var dt: Float = 1.0 / 60.0

        for _ in 0..<repeats {
            let uploadStart = DispatchTime.now().uptimeNanoseconds
            instances.withUnsafeBytes { raw in
                buffer.contents().copyMemory(from: raw.baseAddress!, byteCount: byteCount)
            }
            let uploadEnd = DispatchTime.now().uptimeNanoseconds
            uploadSamples.append(Double(uploadEnd - uploadStart) / 1_000_000)

            guard let commandBuffer = queue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeComputeCommandEncoder()
            else { continue }
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(buffer, offset: 0, index: 0)
            encoder.setBytes(&dt, length: MemoryLayout<Float>.size, index: 1)
            let threads = MTLSize(width: instances.count, height: 1, depth: 1)
            let width = min(pipeline.maxTotalThreadsPerThreadgroup, 256)
            encoder.dispatchThreads(threads, threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
            encoder.endEncoding()

            let computeStart = DispatchTime.now().uptimeNanoseconds
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
            let computeEnd = DispatchTime.now().uptimeNanoseconds
            computeSamples.append(Double(computeEnd - computeStart) / 1_000_000)
        }

        return GPUTimings(
            available: true,
            deviceName: device.name,
            instanceCount: instances.count,
            uploadMilliseconds: median(uploadSamples),
            computeMilliseconds: median(computeSamples),
            notes: "Unified-memory shared buffer; upload is a CPU memcpy into the Metal buffer. Device is \(device.name)."
        )
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }
}
