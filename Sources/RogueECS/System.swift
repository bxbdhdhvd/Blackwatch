/// One simulation step.
///
/// `World.update(deltaTime:)` calls every registered system in order.
/// A system receives the world as `inout` so it can read components,
/// write components, spawn, and despawn.
public protocol System {
    func update(world: inout World, deltaTime: Float)
}
