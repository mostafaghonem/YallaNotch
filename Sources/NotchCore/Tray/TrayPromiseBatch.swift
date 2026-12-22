/// The promised files of one drop, which arrive one at a time and share a staging folder.
public struct TrayPromiseBatch: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        /// More files are coming.
        case waiting
        /// That was the last one. `items` arrived; `failed` says that something did not.
        case finished(items: [TrayItem], failed: Bool)
        /// One more than was announced, after the end.
        case extra
    }

    private var expected = 0
    private var received = 0
    private var items: [TrayItem] = []
    private var failed = false

    public init() {}

    /// Call once for each promise, with the number of names it gives. Some give none and write one.
    public mutating func expect(fileCount: Int) {
        expected += max(fileCount, 1)
    }

    /// One file has arrived, or nil for one that failed or was cancelled.
    public mutating func receive(_ item: TrayItem?) -> Step {
        received += 1
        if let item { items.append(item) } else { failed = true }
        if received < expected { return .waiting }
        return received == expected ? .finished(items: items, failed: failed) : .extra
    }
}
