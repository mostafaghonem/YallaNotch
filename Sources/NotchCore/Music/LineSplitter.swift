import Foundation

/// Cuts a stream of bytes into lines. A line is given out whole or not at all, so a character
/// split between two reads arrives intact: the newline byte is never part of a longer one.
public struct LineSplitter: Sendable {
    private let limit: Int
    private var partial = Data()
    private var isDropping = false

    /// A line longer than `limit` bytes is dropped, so that output without newlines cannot grow
    /// without end. Real lines carry artwork and reach hundreds of kilobytes.
    public init(limit: Int = 32 * 1024 * 1024) {
        self.limit = limit
    }

    public mutating func append(_ chunk: Data) -> [Data] {
        var lines: [Data] = []
        var rest = chunk[...]
        while let newline = rest.firstIndex(of: 0x0A) {
            keep(rest[..<newline])
            if !isDropping && !partial.isEmpty { lines.append(partial) }
            partial = Data()
            isDropping = false
            rest = rest[rest.index(after: newline)...]
        }
        keep(rest)
        return lines
    }

    private mutating func keep(_ bytes: Data) {
        guard !isDropping else { return }
        guard partial.count + bytes.count <= limit else {
            partial = Data()
            isDropping = true
            return
        }
        partial.append(bytes)
    }
}
