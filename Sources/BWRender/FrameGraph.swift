/// Minimal frame graph used to stage photoreal passes without coupling them to a backend.
public struct FrameGraph: Sendable {
    public struct Pass: Sendable {
        public var name: String
        public var writes: [String]
        public var reads: [String]

        public init(name: String, writes: [String] = [], reads: [String] = []) {
            self.name = name
            self.writes = writes
            self.reads = reads
        }
    }

    public private(set) var passes: [Pass] = []

    public init() {}

    public mutating func add(_ pass: Pass) {
        passes.append(pass)
    }

    /// Default photoreal schedule. Backends execute the passes they currently implement.
    public static func photorealDefault() -> FrameGraph {
        var graph = FrameGraph()
        graph.add(Pass(name: "depthPrepass", writes: ["depth", "vis"]))
        graph.add(Pass(name: "shadows", writes: ["shadowAtlas"], reads: ["vis"]))
        graph.add(Pass(name: "gpuCull", writes: ["visibleInstances"], reads: ["depth"]))
        graph.add(Pass(name: "clusteredLighting", writes: ["hdr"], reads: ["vis", "shadowAtlas", "visibleInstances"]))
        graph.add(Pass(name: "globalIllumination", writes: ["hdr"], reads: ["hdr", "depth"]))
        graph.add(Pass(name: "screenSpace", writes: ["hdr"], reads: ["hdr", "depth"]))
        graph.add(Pass(name: "transparency", writes: ["hdr"], reads: ["hdr", "depth"]))
        graph.add(Pass(name: "temporalResolve", writes: ["ldr"], reads: ["hdr"]))
        graph.add(Pass(name: "tonemapUI", writes: ["swapchain"], reads: ["ldr"]))
        return graph
    }
}
