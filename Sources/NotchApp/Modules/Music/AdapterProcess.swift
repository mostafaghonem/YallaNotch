import Foundation
import NotchCore

/// One run of the adapter's stream. Its output ends when the adapter dies, and the adapter dies
/// when `close()` is called or the app does: see `ShellWrapper`.
///
/// Not on the main actor: the system calls the read handler on a queue of its own.
nonisolated final class AdapterProcess {
    let output: AsyncStream<Data>
    private let process = Process()
    private let input = Pipe()
    private let reading: FileHandle
    private let continuation: AsyncStream<Data>.Continuation

    init(_ command: AdapterCommand) throws {
        let pipe = Pipe()
        reading = pipe.fileHandleForReading
        (output, continuation) = AsyncStream.makeStream()

        process.executableURL = URL(filePath: command.executable)
        process.arguments = command.arguments
        process.standardInput = input
        process.standardOutput = pipe
        // Never read, so it must not be a pipe that could fill up.
        process.standardError = FileHandle.nullDevice
        try process.run()

        reading.readabilityHandler = { @Sendable [continuation] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                continuation.finish()
                return
            }
            continuation.yield(data)
        }
    }

    /// Closes the pipe that keeps the adapter alive. It returns at once and needs no run loop, so
    /// it works while the app is quitting.
    func close() {
        reading.readabilityHandler = nil
        continuation.finish()
        try? input.fileHandleForWriting.close()
    }

    /// Runs a `send` or `seek` and does not wait. Its exit status proves nothing: the stream
    /// says what happened.
    static func perform(_ command: AdapterCommand) {
        let process = Process()
        process.executableURL = URL(filePath: command.executable)
        process.arguments = command.arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }
}
