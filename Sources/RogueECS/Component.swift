/// Marker for data that can be attached to an entity.
///
/// Components are plain values: a position, a health pool, a lifetime.
/// The `World` stores each component type in its own sparse set. Game
/// code talks to `add`, `get`, `has`, and `remove` instead of touching
/// those arrays.
public protocol Component: Sendable {}
