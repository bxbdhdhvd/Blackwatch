/// One simulation step on a class `ClassWorld`.
///
/// Systems receive the world object directly. There is no `inout`
/// because every holder already shares the same instance.
public protocol ClassSystem {
    func update(world: ClassWorld, deltaTime: Float)
}
