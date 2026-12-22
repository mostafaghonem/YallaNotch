import Foundation

/// One thing on the tray: a reference to a file or folder, never its content.
public struct TrayItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var bookmark: Data
    public var name: String
    /// Where it was last seen, with links resolved. Two items never share one by a drop.
    public var path: String
    public let addedAt: Date
    /// A copy the tray made itself, in its own folder. Only such a file may ever be deleted.
    public let isOwnedCopy: Bool

    public init(id: UUID, bookmark: Data, name: String, path: String, addedAt: Date, isOwnedCopy: Bool) {
        self.id = id
        self.bookmark = bookmark
        self.name = name
        self.path = path
        self.addedAt = addedAt
        self.isOwnedCopy = isOwnedCopy
    }
}

public enum TrayName {
    /// For showing only. The isolate lays a name out in its own direction inside either interface,
    /// so that an Arabic name keeps its extension at its end.
    public static func display(_ name: String) -> String {
        "\u{2068}\(name)\u{2069}"
    }
}
