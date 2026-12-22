/// Which tab is on screen, and who has to be told when that changes.
public struct TabVisibility: Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        public let hidden: ModuleID?
        public let shown: ModuleID?

        public init(hidden: ModuleID?, shown: ModuleID?) {
            self.hidden = hidden
            self.shown = shown
        }
    }

    private var visible: ModuleID?

    public init() {}

    /// Nil when what is on screen did not change.
    public mutating func update(tab: ModuleID, isExpanded: Bool) -> Change? {
        let new = isExpanded ? tab : nil
        guard new != visible else { return nil }
        defer { visible = new }
        return Change(hidden: visible, shown: new)
    }
}
