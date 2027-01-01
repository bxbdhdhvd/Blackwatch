/// Marker that excludes an entity from default gameplay queries.
public struct Disabled: TrivialComponent {
    public init() {}
}

/// Parent link for transform and scene hierarchies.
public struct Parent: TrivialComponent {
    public var entity: Entity

    public init(_ entity: Entity) {
        self.entity = entity
    }
}

/// Child list maintained by hierarchy helpers. Stored as a managed component.
public struct Children: Component {
    public var entities: [Entity]

    public init(_ entities: [Entity] = []) {
        self.entities = entities
    }
}

/// Debug and editor label.
public struct Name: Component {
    public var value: String

    public init(_ value: String) {
        self.value = value
    }
}
