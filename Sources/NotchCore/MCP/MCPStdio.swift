import Darwin
import Foundation

public enum MCPStdio {
    public static func run(bundle: Bundle) -> Never {
        signal(SIGPIPE, SIG_IGN)
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let socket = (try? MCPSocket.endpoint(bundleID: bundle.bundleIdentifier ?? "")).map(MCPSocket.init(url:))
        let session = MCPSession(version: version) { request, receivedAt in
            await socket?.send(request, receivedAt: receivedAt) ?? .failure(.unavailable)
        }
        DispatchQueue(label: "MCP.stdin").async {
            readInput(session)
            exit(0)
        }
        dispatchMain()
    }

    private static func readInput(_ session: MCPSession) {
        let output = DispatchQueue(label: "MCP.stdout")
        let pending = DispatchGroup()
        let capacity = DispatchSemaphore(value: 32)
        var framing = MCPFraming(limit: MCPFraming.requestLimit)
        var buffer = [UInt8](repeating: 0, count: 8192)
        defer { pending.wait() }
        while true {
            // Use a shared monotonic clock before read, framing or backpressure.
            // Wait for input first so idle time never ages a fresh request.
            var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            let ready = poll(&input, 1, -1)
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { return }
            let receivedAt = mach_continuous_time()
            let count = read(STDIN_FILENO, &buffer, 8192)
            if count < 0, errno == EINTR { continue }
            guard count > 0,
                  let lines = try? framing.feed(Data(buffer.prefix(count)), receivedAt: receivedAt)
            else { return }
            for line in lines {
                capacity.wait()
                pending.enter()
                // Serialize submission only. Later cancellation messages must
                // reach the session while earlier socket calls are pending.
                let submitted = DispatchSemaphore(value: 0)
                Task.detached {
                    await session.submit(line.data, receivedAt: line.receivedAt) { data in
                        output.async {
                            if var data {
                                data.append(10)
                                do { try FileHandle.standardOutput.write(contentsOf: data) }
                                catch { exit(0) }
                            }
                            pending.leave()
                            capacity.signal()
                        }
                    }
                    submitted.signal()
                }
                submitted.wait()
            }
        }
    }
}
