import AppKit
import MetalKit

/// OS window, Metal view, HUD overlay, and the keys / mouse currently held.
@MainActor
public final class Window: NSObject, NSWindowDelegate {
    public let nsWindow: NSWindow
    public let metalView: MetalPlayView
    public let hudView: HUDView
    public private(set) var heldKeys: Set<UInt16> = []
    public private(set) var mouseLeftDown = false
    public var onClose: (() -> Void)?

    public var drawableSize: NSSize {
        metalView.drawableSize
    }

    public init(title: String, width: CGFloat, height: CGFloat) {
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        metalView = MetalPlayView(frame: rect)
        hudView = HUDView(frame: rect)
        nsWindow = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        let container = NSView(frame: rect)
        metalView.autoresizingMask = [.width, .height]
        hudView.autoresizingMask = [.width, .height]
        container.addSubview(metalView)
        container.addSubview(hudView)
        nsWindow.title = title
        nsWindow.contentView = container
        nsWindow.delegate = self
        nsWindow.isReleasedWhenClosed = false
        nsWindow.center()
        nsWindow.setFrameAutosaveName("BlackwatchRoguePlayFight")
        metalView.owner = self
        hudView.owner = self
    }

    public func show() {
        nsWindow.makeKeyAndOrderFront(nil)
        nsWindow.makeFirstResponder(metalView)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func keyDown(_ keyCode: UInt16) -> Bool {
        heldKeys.contains(keyCode)
    }

    fileprivate func noteKey(_ keyCode: UInt16, down: Bool) {
        if down {
            heldKeys.insert(keyCode)
        } else {
            heldKeys.remove(keyCode)
        }
    }

    fileprivate func noteMouse(down: Bool) {
        mouseLeftDown = down
    }

    public func windowDidResignKey(_ notification: Notification) {
        heldKeys.removeAll()
        mouseLeftDown = false
    }

    public func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}

/// Metal view that records key down, key up, and left mouse for the input snapshot.
@MainActor
public final class MetalPlayView: MTKView {
    weak var owner: Window?

    public override var acceptsFirstResponder: Bool { true }

    public override init(frame frameRect: NSRect, device: MTLDevice?) {
        super.init(frame: frameRect, device: device ?? MTLCreateSystemDefaultDevice())
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        clearColor = MTLClearColor(red: 0.53, green: 0.75, blue: 0.92, alpha: 1)
        isPaused = true
        enableSetNeedsDisplay = true
        framebufferOnly = true
    }

    public required init(coder: NSCoder) {
        fatalError("init(coder:) is unused")
    }

    public override func keyDown(with event: NSEvent) {
        owner?.noteKey(event.keyCode, down: true)
    }

    public override func keyUp(with event: NSEvent) {
        owner?.noteKey(event.keyCode, down: false)
    }

    public override func mouseDown(with event: NSEvent) {
        owner?.noteMouse(down: true)
        window?.makeFirstResponder(self)
    }

    public override func mouseUp(with event: NSEvent) {
        owner?.noteMouse(down: false)
    }
}

/// Overlay for HUD text and health bars. Clicks pass through to the Metal view.
@MainActor
public final class HUDView: NSView {
    weak var owner: Window?
    var lines: [String] = []
    var playerHealth: Float = 1
    var playerMaxHealth: Float = 1

    public override var isOpaque: Bool { false }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public override func draw(_ dirtyRect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white,
        ]
        var y = bounds.maxY - 22
        for line in lines {
            (line as NSString).draw(at: NSPoint(x: 14, y: y), withAttributes: attrs)
            y -= 16
        }

        let bar = NSRect(x: 14, y: 16, width: 220, height: 16)
        NSColor.black.withAlphaComponent(0.55).setFill()
        bar.fill()
        let ratio = CGFloat(max(0, min(1, playerHealth / max(playerMaxHealth, 0.001))))
        NSColor(calibratedRed: 0.25, green: 0.85, blue: 0.32, alpha: 1).setFill()
        NSRect(x: bar.minX, y: bar.minY, width: bar.width * ratio, height: bar.height).fill()
        let label = String(format: "HP %.0f / %.0f", playerHealth, playerMaxHealth) as NSString
        label.draw(at: NSPoint(x: 20, y: 16), withAttributes: attrs)
    }
}
