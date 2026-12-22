import Foundation

/// Reads the ends of logs that another program is writing. Opens them for reading only.
enum SessionFiles {
    static let tailLength = 256 * 1024
    private static let longestFirstLine = 1 << 20

    struct Stamp: Equatable {
        let file: UInt64
        let size: Int
        let changed: Date
    }

    static func stamp(of url: URL) -> Stamp? {
        var info = stat()
        guard stat(url.path(percentEncoded: false), &info) == 0 else { return nil }
        return stamp(info)
    }

    private static func stamp(_ info: stat) -> Stamp {
        let time = info.st_mtimespec
        return Stamp(
            file: UInt64(info.st_ino), size: Int(info.st_size),
            changed: Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1e9))
    }

    struct Tail {
        /// Of the file that was read, even if another has since taken its name.
        let stamp: Stamp
        /// Whole lines, and last the one still being written, if any.
        let lines: [Data]
        /// Where the line still being written starts.
        let complete: Int
    }

    /// The lines of the last `tailLength` bytes. The one they start in the middle of is left out.
    static func tail(of url: URL) -> Tail? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var info = stat()
        guard fstat(handle.fileDescriptor, &info) == 0 else { return nil }
        let stamp = stamp(info)
        // One byte earlier, so that a line that starts exactly here is not taken for a broken one.
        let start = max(0, stamp.size - tailLength - 1)
        guard (try? handle.seek(toOffset: UInt64(start))) != nil,
            var data = try? handle.read(upToCount: stamp.size - start)
        else { return Tail(stamp: stamp, lines: [], complete: 0) }
        let newline = UInt8(ascii: "\n")
        let complete = data.lastIndex(of: newline).map { start + data.distance(from: data.startIndex, to: $0) + 1 }
        if start > 0 {
            data = data.firstIndex(of: newline).map { data[data.index(after: $0)...] } ?? Data()
        }
        return Tail(stamp: stamp, lines: data.split(separator: newline).map { Data($0) }, complete: complete ?? start)
    }

    enum FirstLine {
        case line(Data)
        /// Still being written.
        case unfinished
        case unreadable
    }

    static func firstLine(of url: URL) -> FirstLine {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .unreadable }
        defer { try? handle.close() }
        var data = Data()
        while data.count < longestFirstLine {
            guard let chunk = try? handle.read(upToCount: 64 * 1024), !chunk.isEmpty else { return .unfinished }
            if let end = chunk.firstIndex(of: UInt8(ascii: "\n")) {
                return .line(data + chunk[chunk.startIndex..<end])
            }
            data.append(chunk)
        }
        return .unreadable
    }
}

/// What was last found at the end of each log, so that an unchanged one is not read again, and a
/// finding is kept while it moves out of the tail.
struct TailMemory<Finding> {
    private struct Entry {
        let stamp: SessionFiles.Stamp
        let complete: Int
        let finding: Finding?
    }

    private var entries: [URL: Entry] = [:]

    /// `combine` gets what the tail says now and what it said before. It is given the old finding
    /// only when everything added since then was in the tail, so that nothing newer was missed.
    mutating func finding(
        at url: URL, parse: ([Data]) -> Finding?, combine: (_ new: Finding?, _ old: Finding?) -> Finding?
    ) -> Finding? {
        guard let stamp = SessionFiles.stamp(of: url) else { return nil }
        let old = entries[url]
        if let old, old.stamp == stamp { return old.finding }
        guard let tail = SessionFiles.tail(of: url) else { return nil }
        let isContinuation = old.map {
            $0.stamp.file == tail.stamp.file && tail.stamp.size >= $0.stamp.size
                && tail.stamp.size - $0.complete <= SessionFiles.tailLength
        } ?? false
        let finding = combine(parse(tail.lines), isContinuation ? old?.finding : nil)
        entries[url] = Entry(stamp: tail.stamp, complete: tail.complete, finding: finding)
        return finding
    }
}
