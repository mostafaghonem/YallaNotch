import Foundation

struct MCPFraming {
    static let requestLimit = 64 * 1024
    static let frameLimit = 1024 * 1024

    private let limit: Int
    private var pending = Data()
    private var failed = false

    init(limit: Int) {
        self.limit = limit
    }

    mutating func feed(_ chunk: Data) throws -> [Data] {
        guard !failed else { throw MCPFailure.tooLarge }
        var lines: [Data] = []
        for byte in chunk {
            if byte == 10 {
                if pending.last == 13 { pending.removeLast() }
                lines.append(pending)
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
