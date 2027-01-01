#if os(macOS)
import AppKit
import Metal
import QuartzCore
import BWCore

private final class WindowParts: @unchecked Sendable {
    var window: NSWindow!
    var layer: CAMetalLayer!
}

/// Native macOS host: AppKit window, Metal layer, and a 120 Hz display link.
public final class AppleHost: NSObject, PlatformHost, NSWindowDelegate, @unchecked Sendable {
    public private(set) var input = InputState()
    public var shouldClose: Bool { input.quitRequested }

    public let window: NSWindow
    public let metalLayer: CAMetalLayer
    public let config: WindowConfig

    public override init() {
        self.config = WindowConfig()
        let parts = WindowParts()
        MainActor.assumeIsolated {
            let built = AppleHost.makeWindow(config: WindowConfig())
            parts.window = built.window
            parts.layer = built.layer
        }
        self.window = parts.window
        self.metalLayer = parts.layer
        super.init()
        MainActor.assumeIsolated {
            window.delegate = self
        }
    }

    public init(config: WindowConfig) {
        self.config = config
        let parts = WindowParts()
        MainActor.assumeIsolated {
            let built = AppleHost.makeWindow(config: config)
            parts.window = built.window
            parts.layer = built.layer
        }
        self.window = parts.window
        self.metalLayer = parts.layer
        super.init()
        MainActor.assumeIsolated {
            window.delegate = self
        }
    }

    public func pumpEvents() {
        MainActor.assumeIsolated {
            while let event = NSApp.nextEvent(
                matching: .any,
                until: nil,
                inMode: .default,
                dequeue: true
            ) {
                if event.type == .keyDown {
                    input.keysDown.insert(event.keyCode)
                } else if event.type == .keyUp {
                    input.keysDown.remove(event.keyCode)
                }
                NSApp.sendEvent(event)
            }
        }
    }

    public func windowWillClose(_ notification: Notification) {
        input.quitRequested = true
    }

    @MainActor
    private static func makeWindow(config: WindowConfig) -> (window: NSWindow, layer: CAMetalLayer) {
        let rect = NSRect(x: 0, y: 0, width: config.width, height: config.height)
        let window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        let layer = CAMetalLayer()
        window.title = config.title
        window.center()
        let view = NSView(frame: rect)
        view.wantsLayer = true
        layer.frame = view.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.contentsScale = window.backingScaleFactor
        view.layer = layer
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        return (window, layer)
    }
}
#endif
