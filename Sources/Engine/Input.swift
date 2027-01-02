import Foundation

/// Device snapshot for the current frame. The window delivers keys; the loop polls.
public final class Input {
    public var axisX: Float = 0
    public var axisY: Float = 0
    public private(set) var held: Set<UInt16> = []

    public init() {}

    public func setKey(_ keyCode: UInt16, down: Bool) {
        if down {
            held.insert(keyCode)
        } else {
            held.remove(keyCode)
        }
    }

    public func keyDown(_ keyCode: UInt16) -> Bool {
        held.contains(keyCode)
    }

    /// Rebuilds the WASD axes from the keys held this frame.
    @MainActor
    public func poll(window: Window) {
        held = window.heldKeys
        axisX = 0
        axisY = 0
        if keyDown(Key.a) || keyDown(Key.left) { axisX -= 1 }
        if keyDown(Key.d) || keyDown(Key.right) { axisX += 1 }
        if keyDown(Key.s) || keyDown(Key.down) { axisY -= 1 }
        if keyDown(Key.w) || keyDown(Key.up) { axisY += 1 }
    }
}

/// macOS virtual key codes used by the demo.
public enum Key {
    public static let a: UInt16 = 0
    public static let s: UInt16 = 1
    public static let d: UInt16 = 2
    public static let w: UInt16 = 13
    public static let left: UInt16 = 123
    public static let right: UInt16 = 124
    public static let down: UInt16 = 125
    public static let up: UInt16 = 126
}
