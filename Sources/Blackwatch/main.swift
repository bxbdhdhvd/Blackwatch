import BWEngine
import BWCore
import Foundation

@main
struct BlackwatchMain {
    static func main() {
        var headless = true
        var frames = 120
        var entities = 10_000
        var hz = 120.0

        var args = Array(CommandLine.arguments.dropFirst())
        while let arg = args.first {
            args.removeFirst()
            switch arg {
            case "--window":
                headless = false
            case "--headless":
                headless = true
            case "--frames":
                if let value = args.first, let parsed = Int(value) {
                    frames = parsed
                    args.removeFirst()
                }
            case "--entities":
                if let value = args.first, let parsed = Int(value) {
                    entities = parsed
                    args.removeFirst()
                }
            case "--hz":
                if let value = args.first, let parsed = Double(value) {
                    hz = parsed
                    args.removeFirst()
                }
            default:
                break
            }
        }

        #if os(macOS)
        if !headless {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
        }
        #endif

        let engine = Engine(
            config: EngineConfig(
                targetHz: hz,
                headless: headless,
                maxFrames: frames,
                seedEntities: entities
            )
        )
        engine.run()
        print(
            String(
                format: "frames=%llu live=%d cpu=%.3fms dropped=%llu",
                engine.stats.frameIndex,
                engine.stats.liveEntities,
                engine.stats.cpuMilliseconds,
                engine.stats.droppedFrames
            )
        )
    }
}

#if os(macOS)
import AppKit
#endif
