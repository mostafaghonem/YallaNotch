import Foundation

/// Runs a program to its end, or stops it: at the time limit, when the caller is cancelled, or
/// when it says too much. It returns only once the program is gone, and the program also dies
/// if the app does: see `ShellWrapper`.
public enum TimedCommand {
    public struct Output: Sendable {
        public let data: Data
        /// False when the program was stopped, so `data` may be cut off.
        public let finished: Bool
    }

    private static let largestAnswer = 4 << 20

    public static func run(_ program: [String], environment: [String: String], limit: Duration) async -> Output {
        let wrapped = ShellWrapper.command(running: program)
        let process = Process()
        let input = Pipe()
        let pipe = Pipe()
        process.executableURL = URL(filePath: wrapped.executable)
        process.arguments = wrapped.arguments
        process.environment = environment
        process.currentDirectoryURL = URL(filePath: "/")
        process.standardInput = input
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let (chunks, continuation) = AsyncStream<Data?>.makeStream()
        let (exits, exited) = AsyncStream<Void>.makeStream()
        process.terminationHandler = { _ in exited.finish() }
        do { try process.run() } catch { return Output(data: Data(), finished: false) }

        let reading = pipe.fileHandleForReading
        reading.readabilityHandler = { @Sendable handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                // Nil is the program's own end.
                continuation.yield(nil)
                continuation.finish()
                return
            }
            continuation.yield(data)
        }
        let deadline = Task {
            try? await Task.sleep(for: limit)
            continuation.finish()
        }

        var data = Data()
        var finished = false
        // Cancelling the caller ends this loop too.
        for await chunk in chunks {
            guard let chunk else {
                finished = true
                break
            }
            data.append(chunk)
            if data.count > largestAnswer { break }
        }
        deadline.cancel()
        reading.readabilityHandler = nil
        continuation.finish()
        // The shell takes this as the word to stop the program, if it still runs.
        try? input.fileHandleForWriting.close()
        // Waited for in a task of its own, which a cancelled caller cannot cut short.
        await Task { for await _ in exits {} }.value
        return Output(data: data, finished: finished)
    }
}
