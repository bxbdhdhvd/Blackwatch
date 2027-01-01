/// Simulation step for dictionary-backed `Scene` (distinct from ECSCore's world `System`).
public protocol System {
    func update(scene: Scene, deltaTime: Float)
}