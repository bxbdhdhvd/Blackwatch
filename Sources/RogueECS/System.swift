/// One simulation step.
///
/// `World.update(deltaTime:)` calls every registered system in order.
/// A system receives the shared `World` object so it can read components,
/// write components, spawn, and despawn.
public protocol System {
    func update(world: World, deltaTime: Float)
}
