import Foundation

/// Where keyboard focus goes among the tray's items, given in their order.
public enum TrayFocus {
    /// The next item, or the one before, going round at the ends. Without focus, the near end.
    public static func step(from focused: UUID?, in items: [UUID], backwards: Bool) -> UUID? {
        guard let focused, let index = items.firstIndex(of: focused) else {
            return backwards ? items.last : items.first
        }
        return items[(index + (backwards ? items.count - 1 : 1)) % items.count]
    }

    /// The item after `removed`, else the one before, else none.
    public static func after(removing removed: UUID, from items: [UUID]) -> UUID? {
        guard let index = items.firstIndex(of: removed) else { return nil }
        if index + 1 < items.count { return items[index + 1] }
        return index > 0 ? items[index - 1] : nil
    }
}
