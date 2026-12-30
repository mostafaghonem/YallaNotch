import Foundation

struct MCPFraming {
    static let requestLimit = 64 * 1024
    static let frameLimit = 1024 * 1024

    struct Line {
        let data: Data
        let receivedAt: UInt64
    }

    private let limit: Int
    private var firstRead: UInt64 = 0
    private var pending = Data()
    private var failed = false

    init(limit: Int) {
        self.limit = limit
    }

    mutating func feed(_ chunk: Data) throws -> [Data] {
        try feed(chunk, receivedAt: mach_continuous_time()).map(\.data)
    }

    /// A partial line belongs to its first read. The next line starts in the
    /// chunk containing the delimiter, even if it also spans several reads.
    mutating func feed(_ chunk: Data, receivedAt: UInt64) throws -> [Line] {
        guard !failed else { throw MCPFailure.tooLarge }
        var lines: [Line] = []
        if pending.isEmpty { firstRead = receivedAt }
        for byte in chunk {
            if byte == 10 {
                if pending.last == 13 { pending.removeLast() }
                lines.append(Line(data: pending, receivedAt: firstRead))
                firstRead = receivedAt
                pending = Data()
            } else if pending.count < limit || (pending.count == limit && byte == 13) {
                // Allow the CR of a split delimiter after a full-size payload.
                pending.append(byte)
            } else {
                failed = true
                throw MCPFailure.tooLarge
            }
        }
        return lines
    }
}
