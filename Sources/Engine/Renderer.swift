import AppKit
import Metal
import MetalKit
import RogueECS
import simd

/// Draws living entities that have `Position3` and `MeshRef` with a perspective Metal pass.
@MainActor
public final class Renderer: NSObject, MTKViewDelegate {
    public private(set) var metalReady = false
    public private(set) var lastError: String?

    private var device: MTLDevice?
    private var queue: MTLCommandQueue?
    private var meshPipeline: MTLRenderPipelineState?
    private var linePipeline: MTLRenderPipelineState?
    private var depthState: MTLDepthStencilState?
    private var cubeVertexBuffer: MTLBuffer?
    private var cubeIndexBuffer: MTLBuffer?
    private var cubeIndexCount = 0
    private var gridVertexBuffer: MTLBuffer?
    private var gridVertexCount = 0

    private var world: World?
    private var camera: Entity?
    private var assets: Assets?

    public override init() {
        super.init()
        setupMetal()
    }

    public func attach(to view: MTKView) {
        view.device = device
        view.delegate = self
        if let device {
            view.depthStencilPixelFormat = .depth32Float
            _ = device
        }
    }

    public func draw(
        world: World,
        camera: Entity,
        assets: Assets,
        view: MTKView
    ) {
        self.world = world
        self.camera = camera
        self.assets = assets
        view.needsDisplay = true
        view.draw()
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        guard metalReady,
              let world,
              let camera,
              let assets,
              let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let queue,
              let meshPipeline,
              let linePipeline,
              let depthState,
              let cubeVertexBuffer,
              let cubeIndexBuffer,
              let gridVertexBuffer
        else { return }

        descriptor.depthAttachment.loadAction = .clear
        descriptor.depthAttachment.storeAction = .dontCare
        descriptor.depthAttachment.clearDepth = 1

        guard let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
        else { return }

        let size = view.drawableSize
        let aspect = Float(size.width / max(size.height, 1))
        let eyePose = world.get(Position3.self, from: camera) ?? Position3(x: 0, y: 4.7, z: -8.5)
        let cameraComponent = world.get(Camera.self, from: camera) ?? Camera()
        let eye = SIMD3(eyePose.x, eyePose.y, eyePose.z)
        let target = SIMD3(cameraComponent.lookX, cameraComponent.lookY, cameraComponent.lookZ)
        let viewMatrix = Math3D.lookAt(eye: eye, target: target, up: SIMD3(0, 1, 0))
        let projection = Math3D.perspective(
            fovYDegrees: cameraComponent.fovY,
            aspect: aspect,
            near: 0.1,
            far: 200
        )
        let viewProjection = projection * viewMatrix

        encoder.setDepthStencilState(depthState)
        encoder.setCullMode(.back)
        encoder.setFrontFacing(.counterClockwise)

        var gridUniforms = Uniforms(
            mvp: viewProjection,
            model: matrix_identity_float4x4,
            color: SIMD4(0.22, 0.42, 0.18, 1),
            lightDir: SIMD3(0.35, 0.85, 0.25)
        )
        encoder.setRenderPipelineState(linePipeline)
        encoder.setVertexBuffer(gridVertexBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&gridUniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&gridUniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: gridVertexCount)

        encoder.setRenderPipelineState(meshPipeline)
        encoder.setVertexBuffer(cubeVertexBuffer, offset: 0, index: 0)

        world.forEachEntity { entity in
            guard assets.mesh(id: world.get(MeshRef.self, from: entity)?.meshId ?? 0) != nil,
                  let pose = world.get(Position3.self, from: entity),
                  let meshRef = world.get(MeshRef.self, from: entity)
            else { return }
            if world.has(Camera.self, on: entity) { return }

            let rotation = world.get(Rotation3.self, from: entity) ?? Rotation3()
            let model =
                Math3D.translation(SIMD3(pose.x, pose.y, pose.z))
                * Math3D.rotationYawPitchRoll(yaw: rotation.yaw, pitch: rotation.pitch, roll: rotation.roll)
                * Math3D.scale(SIMD3(meshRef.scaleX, meshRef.scaleY, meshRef.scaleZ))
            var color = Self.simdColor(assets.texture(id: meshRef.textureId)?.color ?? .white)
            if let part = world.get(BodyPart.self, from: entity) {
                let parent = Entity(index: part.parentIndex, name: "", version: part.parentVersion)
                if let flash = world.get(HitFlash.self, from: parent), flash.remaining > 0 {
                    color = SIMD4(1, 0.35, 0.28, 1)
                }
            }
            var uniforms = Uniforms(
                mvp: viewProjection * model,
                model: model,
                color: color,
                lightDir: SIMD3(0.35, 0.85, 0.25)
            )
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: cubeIndexCount,
                indexType: .uint16,
                indexBuffer: cubeIndexBuffer,
                indexBufferOffset: 0
            )
        }

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private func setupMetal() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            lastError = "Metal device is unavailable"
            return
        }
        self.device = device
        queue = device.makeCommandQueue()

        do {
            let library = try device.makeLibrary(source: Self.shaderSource, options: nil)
            let meshDescriptor = MTLRenderPipelineDescriptor()
            meshDescriptor.vertexFunction = library.makeFunction(name: "mesh_vertex")
            meshDescriptor.fragmentFunction = library.makeFunction(name: "mesh_fragment")
            meshDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            meshDescriptor.depthAttachmentPixelFormat = .depth32Float
            let vertexDescriptor = MTLVertexDescriptor()
            vertexDescriptor.attributes[0].format = .float3
            vertexDescriptor.attributes[0].offset = 0
            vertexDescriptor.attributes[0].bufferIndex = 0
            vertexDescriptor.attributes[1].format = .float3
            vertexDescriptor.attributes[1].offset = MemoryLayout<SIMD3<Float>>.stride
            vertexDescriptor.attributes[1].bufferIndex = 0
            vertexDescriptor.layouts[0].stride = MemoryLayout<MeshVertex>.stride
            meshDescriptor.vertexDescriptor = vertexDescriptor
            meshPipeline = try device.makeRenderPipelineState(descriptor: meshDescriptor)

            let lineDescriptor = MTLRenderPipelineDescriptor()
            lineDescriptor.vertexFunction = library.makeFunction(name: "line_vertex")
            lineDescriptor.fragmentFunction = library.makeFunction(name: "line_fragment")
            lineDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            lineDescriptor.depthAttachmentPixelFormat = .depth32Float
            linePipeline = try device.makeRenderPipelineState(descriptor: lineDescriptor)
        } catch {
            lastError = "Metal shader compile failed: \(error)"
            return
        }

        let depthDescriptor = MTLDepthStencilDescriptor()
        depthDescriptor.depthCompareFunction = .less
        depthDescriptor.isDepthWriteEnabled = true
        depthState = device.makeDepthStencilState(descriptor: depthDescriptor)

        let cube = Self.makeCube()
        cubeVertexBuffer = device.makeBuffer(
            bytes: cube.vertices,
            length: MemoryLayout<MeshVertex>.stride * cube.vertices.count,
            options: .storageModeShared
        )
        cubeIndexBuffer = device.makeBuffer(
            bytes: cube.indices,
            length: MemoryLayout<UInt16>.stride * cube.indices.count,
            options: .storageModeShared
        )
        cubeIndexCount = cube.indices.count

        let grid = Self.makeGrid(halfExtent: 16, step: 1)
        gridVertexBuffer = device.makeBuffer(
            bytes: grid,
            length: MemoryLayout<SIMD3<Float>>.stride * grid.count,
            options: .storageModeShared
        )
        gridVertexCount = grid.count
        metalReady = meshPipeline != nil && linePipeline != nil && cubeVertexBuffer != nil
        if !metalReady {
            lastError = lastError ?? "Metal buffers failed to allocate"
        }
    }

    private static func simdColor(_ color: NSColor) -> SIMD4<Float> {
        let converted = color.usingColorSpace(.deviceRGB) ?? color
        return SIMD4(
            Float(converted.redComponent),
            Float(converted.greenComponent),
            Float(converted.blueComponent),
            Float(converted.alphaComponent)
        )
    }

    private static func makeCube() -> (vertices: [MeshVertex], indices: [UInt16]) {
        let faces: [(SIMD3<Float>, [SIMD3<Float>])] = [
            (SIMD3(0, 0, 1), [SIMD3(-0.5, -0.5, 0.5), SIMD3(0.5, -0.5, 0.5), SIMD3(0.5, 0.5, 0.5), SIMD3(-0.5, 0.5, 0.5)]),
            (SIMD3(0, 0, -1), [SIMD3(0.5, -0.5, -0.5), SIMD3(-0.5, -0.5, -0.5), SIMD3(-0.5, 0.5, -0.5), SIMD3(0.5, 0.5, -0.5)]),
            (SIMD3(0, 1, 0), [SIMD3(-0.5, 0.5, 0.5), SIMD3(0.5, 0.5, 0.5), SIMD3(0.5, 0.5, -0.5), SIMD3(-0.5, 0.5, -0.5)]),
            (SIMD3(0, -1, 0), [SIMD3(-0.5, -0.5, -0.5), SIMD3(0.5, -0.5, -0.5), SIMD3(0.5, -0.5, 0.5), SIMD3(-0.5, -0.5, 0.5)]),
            (SIMD3(1, 0, 0), [SIMD3(0.5, -0.5, 0.5), SIMD3(0.5, -0.5, -0.5), SIMD3(0.5, 0.5, -0.5), SIMD3(0.5, 0.5, 0.5)]),
            (SIMD3(-1, 0, 0), [SIMD3(-0.5, -0.5, -0.5), SIMD3(-0.5, -0.5, 0.5), SIMD3(-0.5, 0.5, 0.5), SIMD3(-0.5, 0.5, -0.5)]),
        ]
        var vertices: [MeshVertex] = []
        var indices: [UInt16] = []
        for (normal, corners) in faces {
            let base = UInt16(vertices.count)
            for corner in corners {
                vertices.append(MeshVertex(position: corner, normal: normal))
            }
            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
        return (vertices, indices)
    }

    private static func makeGrid(halfExtent: Int, step: Int) -> [SIMD3<Float>] {
        var lines: [SIMD3<Float>] = []
        let extent = Float(halfExtent)
        var i = -halfExtent
        while i <= halfExtent {
            let v = Float(i)
            lines.append(SIMD3(-extent, 0, v))
            lines.append(SIMD3(extent, 0, v))
            lines.append(SIMD3(v, 0, -extent))
            lines.append(SIMD3(v, 0, extent))
            i += step
        }
        return lines
    }

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct MeshVertex {
        float3 position [[attribute(0)]];
        float3 normal [[attribute(1)]];
    };

    struct Uniforms {
        float4x4 mvp;
        float4x4 model;
        float4 color;
        float3 lightDir;
        float pad;
    };

    struct VSOut {
        float4 position [[position]];
        float3 normal;
    };

    vertex VSOut mesh_vertex(MeshVertex in [[stage_in]], constant Uniforms& u [[buffer(1)]]) {
        VSOut out;
        out.position = u.mvp * float4(in.position, 1.0);
        out.normal = (u.model * float4(in.normal, 0.0)).xyz;
        return out;
    }

    fragment float4 mesh_fragment(VSOut in [[stage_in]], constant Uniforms& u [[buffer(1)]]) {
        float3 n = normalize(in.normal);
        float ndotl = saturate(dot(n, normalize(u.lightDir)));
        float lighting = 0.30 + 0.70 * ndotl;
        return float4(u.color.rgb * lighting, 1.0);
    }

    vertex float4 line_vertex(const device float3* positions [[buffer(0)]],
                              constant Uniforms& u [[buffer(1)]],
                              uint vid [[vertex_id]]) {
        return u.mvp * float4(positions[vid], 1.0);
    }

    fragment float4 line_fragment(constant Uniforms& u [[buffer(1)]]) {
        return u.color;
    }
    """
}

private struct MeshVertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
}

private struct Uniforms {
    var mvp: simd_float4x4
    var model: simd_float4x4
    var color: SIMD4<Float>
    var lightDir: SIMD3<Float>
    var pad: Float = 0
}
