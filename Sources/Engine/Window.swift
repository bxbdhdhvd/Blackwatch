import AppKit
import MetalKit

/// OS window, Metal view, HUD overlay, and the keys currently held.
@MainActor
public final class Window: NSObject, NSWindowDelegate {
    public let nsWindow: NSWindow
    public let metalView: MetalPlayView
    public let hudView: HUDView
    public private(set) var heldKeys: Set<UInt16> = []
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
        nsWindow.setFrameAutosaveName("BlackwatchRoguePlay3D")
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

    public func windowDidResignKey(_ notification: Notification) {
        heldKeys.removeAll()
    }

    public func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}

/// Metal view that records key down and key up for the input snapshot.
@MainActor
public final class MetalPlayView: MTKView {
    weak var owner: Window?

    public override var acceptsFirstResponder: Bool { true }

    public override init(frame frameRect: NSRect, device: MTLDevice?) {
        super.init(frame: frameRect, device: device ?? MTLCreateSystemDefaultDevice())
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        clearColor = MTLClearColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1)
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

    public override func flagsChanged(with event: NSEvent) {
        let shiftDown = event.modifierFlags.contains(.shift)
        owner?.noteKey(Key.shift, down: shiftDown)
    }
}

/// Transparent overlay for the HUD. Clicks pass through to the Metal view.
@MainActor
public final class HUDView: NSView {
    weak var owner: Window?
    var lines: [String] = []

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
    }
}
