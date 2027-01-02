import Foundation

/// Device snapshot for the current frame. The window delivers keys and mouse; the loop polls.
public final class Input {
    public var axisX: Float = 0
    public var axisZ: Float = 0
    public var jumpHeld: Bool = false
    public var jumpPressed: Bool = false
    public var attackHeld: Bool = false
    public var attackPressed: Bool = false
    public private(set) var held: Set<UInt16> = []
    private var jumpWasDown = false
    private var attackWasDown = false

    public init() {}

    public func keyDown(_ keyCode: UInt16) -> Bool {
        held.contains(keyCode)
    }

    /// Rebuilds movement, jump, and attack from the keys and mouse held this frame.
    @MainActor
    public func poll(window: Window) {
        held = window.heldKeys
        axisX = 0
        axisZ = 0
        if keyDown(Key.a) || keyDown(Key.left) { axisX -= 1 }
        if keyDown(Key.d) || keyDown(Key.right) { axisX += 1 }
        if keyDown(Key.s) || keyDown(Key.down) { axisZ -= 1 }
        if keyDown(Key.w) || keyDown(Key.up) { axisZ += 1 }

        jumpHeld = keyDown(Key.space)
        jumpPressed = jumpHeld && !jumpWasDown
        jumpWasDown = jumpHeld

        attackHeld = keyDown(Key.f) || window.mouseLeftDown
        attackPressed = attackHeld && !attackWasDown
        attackWasDown = attackHeld
    }
}

/// macOS virtual key codes used by the demo.
public enum Key {
    public static let a: UInt16 = 0
    public static let s: UInt16 = 1
    public static let d: UInt16 = 2
    public static let f: UInt16 = 3
    public static let w: UInt16 = 13
    public static let space: UInt16 = 49
    public static let left: UInt16 = 123
    public static let right: UInt16 = 124
    public static let down: UInt16 = 125
    public static let up: UInt16 = 126
}
