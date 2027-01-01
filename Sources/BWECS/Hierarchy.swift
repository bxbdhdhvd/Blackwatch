extension World {
    /// Parents `child` to `parent` and keeps the `Children` list in sync.
    public func setParent(_ child: Entity, to parent: Entity) {
        precondition(isAlive(child) && isAlive(parent), "hierarchy requires live entities")
        precondition(child != parent, "entity cannot parent itself")

        if let existing = get(child, Parent.self) {
            removeChild(existing.entity, child: child)
        }

        set(child, Parent(parent))
        if var children = get(parent, Children.self) {
            if !children.entities.contains(child) {
                children.entities.append(child)
                set(parent, children)
            }
        } else {
            set(parent, Children([child]))
        }
    }

    public func clearParent(_ child: Entity) {
        guard let parent = get(child, Parent.self) else { return }
        removeChild(parent.entity, child: child)
        remove(child, Parent.self)
    }

    public func children(of entity: Entity) -> [Entity] {
        get(entity, Children.self)?.entities ?? []
    }

    private func removeChild(_ parent: Entity, child: Entity) {
        guard isAlive(parent) else { return }
        modify(parent, Children.self) { children in
            children.entities.removeAll { $0 == child }
        }
    }
}
