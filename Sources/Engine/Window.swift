import AppKit

/// OS window and the keys currently held. Drawing stays in `Renderer`.
@MainActor
public final class Window: NSObject, NSWindowDelegate {
    public let nsWindow: NSWindow
    public let view: PlayView
    public private(set) var heldKeys: Set<UInt16> = []
    public var onClose: (() -> Void)?

    public var drawableSize: NSSize {
        view.bounds.size
    }

    public init(title: String, width: CGFloat, height: CGFloat) {
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        view = PlayView(frame: rect)
        nsWindow = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        nsWindow.title = title
        nsWindow.contentView = view
        nsWindow.delegate = self
        nsWindow.isReleasedWhenClosed = false
        nsWindow.center()
        nsWindow.setFrameAutosaveName("BlackwatchRoguePlay")
        view.owner = self
    }

    public func show() {
        nsWindow.makeKeyAndOrderFront(nil)
        nsWindow.makeFirstResponder(view)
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

    public func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}

/// First responder that records key down and key up for the input snapshot.
@MainActor
public final class PlayView: NSView {
    weak var owner: Window?
    var drawHandler: ((NSRect) -> Void)?

    public override var isFlipped: Bool { false }
    public override var acceptsFirstResponder: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        drawHandler?(bounds)
    }

    public override func keyDown(with event: NSEvent) {
        owner?.noteKey(event.keyCode, down: true)
    }

    public override func keyUp(with event: NSEvent) {
        owner?.noteKey(event.keyCode, down: false)
    }

    public override func flagsChanged(with event: NSEvent) {
        // Modifier keys are unused by the demo.
    }
}
