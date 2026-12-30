import Darwin
import Foundation
import Synchronization
import Testing
@testable import NotchCore

struct MCPSocketTests {
    private let dir = URL(fileURLWithPath: "/tmp/yn-\(UUID().uuidString)")
    private var url: URL { dir.appending(path: "mcp.sock") }
    private func cleanup() { try? FileManager.default.removeItem(at: dir) }
    private let success = MCPReply.success(Data("[]".utf8))

    @Test func privateRoundTripAndStop() async throws {
        defer { cleanup() }
        let server = MCPSocket(url: url), client = MCPSocket(url: url)
        #expect(await client.send(.list) == .failure(.unavailable))
        #expect(!FileManager.default.fileExists(atPath: dir.path))
        try server.start { _ in success }
        defer { server.stop() }
        for (path, mode) in [(dir, 0o700), (url, 0o600)] {
            let attrs = try FileManager.default.attributesOfItem(atPath: path.path)
            #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == mode)
        }
        #expect(await client.send(.list) == success)
        server.stop()
        #expect(await client.send(.list) == .failure(.unavailable))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func lostReplyIsNotReplayed() async throws {
        defer { cleanup() }
        let server = MCPSocket(url: url), calls = Mutex(0)
        try server.start { _ in
            calls.withLock { $0 += 1 }
            server.stop()
            return success
        }
        defer { server.stop() }
        let request = MCPRequest.call(name: "stop_focus", arguments: Data("{}".utf8))
        #expect(await MCPSocket(url: url).send(request) == .failure(.outcomeUnknown))
        #expect(calls.withLock { $0 } == 1)
    }

    @Test func existingPathIsPreserved() throws {
        defer { cleanup() }
        let server = MCPSocket(url: url)
        try server.start { _ in success }
        try FileManager.default.removeItem(at: url)
        let bytes = Data("keep".utf8)
        try bytes.write(to: url)
        server.stop()
        #expect(throws: (any Error).self) { try server.start { _ in success } }
        #expect(try Data(contentsOf: url) == bytes)
        let file = dir.appending(path: "target")
        try FileManager.default.moveItem(at: url, to: file)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: file)
        #expect(throws: (any Error).self) { try server.start { _ in success } }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: url.path) == file.path)
    }

    @Test func secondListenerCannotTakeOver() async throws {
        defer { cleanup() }
        let first = MCPSocket(url: url), second = MCPSocket(url: url)
        try first.start { _ in success }
        defer { first.stop() }
        #expect(throws: (any Error).self) { try second.start { _ in .failure(.editing) } }
        second.stop()
        #expect(await second.send(.list) == success)
    }

    @Test(arguments: [false, true])
    func replacementWithInheritedDirectoryDescriptor(failStart: Bool) async throws {
        defer { cleanup() }
        let first = MCPSocket(url: url), replacement = MCPSocket(url: url)
        var inherited: Int32 = -1
        defer { if inherited >= 0 { close(inherited) } }
        func startFirst() throws {
            try first.start(onDirectoryLocked: { inherited = dup($0) }) { _ in success }
        }
        if failStart {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            try Data().write(to: url)
            #expect(throws: MCPFailure.unavailable) { try startFirst() }
            try FileManager.default.removeItem(at: url)
        } else {
            try startFirst()
            first.stop()
        }
        try #require(inherited >= 0)
        try replacement.start { _ in success }
        defer { replacement.stop() }
        #expect(await MCPSocket(url: url).send(.list) == success)
    }

    @Test func simultaneousStartsHaveOneWinner() async throws {
        defer { cleanup() }
        let candidates = (0..<8).map { _ in MCPSocket(url: url) }
        defer { candidates.forEach { $0.stop() } }
        let winners = await withTaskGroup(of: Int.self) { group in
            for candidate in candidates {
                group.addTask {
                    do { try candidate.start { _ in success }; return 1 }
                    catch { return 0 }
                }
            }
            return await group.reduce(0, +)
        }
        #expect(winners == 1)
        #expect(await MCPSocket(url: url).send(.list) == success)
    }

    @Test(arguments: [mode_t(0o600), mode_t(0o755)])
    func staleSocketIsReplaced(mode: mode_t) async throws {
        defer { cleanup() }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        let stale = try connectPeer(bindOnly: true)
        close(stale)
        try #require(chmod(url.path, mode) == 0)
        let server = MCPSocket(url: url)
        try server.start { _ in success }
        defer { server.stop() }
        #expect(await MCPSocket(url: url).send(.list) == success)
    }

    @Test func loosePermissionsNeverAllowAClientOrLiveTakeover() async throws {
        defer { cleanup() }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        let live = try connectPeer(bindOnly: true)
        defer { close(live) }
        try #require(chmod(url.path, 0o755) == 0 && listen(live, 2) == 0)
        let challenger = MCPSocket(url: url)
        #expect(await challenger.send(.list) == .failure(.unavailable))
        var item = pollfd(fd: live, events: Int16(POLLIN), revents: 0)
        #expect(poll(&item, 1, 0) == 0)
        #expect(throws: MCPFailure.unavailable) { try challenger.start { _ in success } }
        let probe = try connectPeer()
        close(probe)
    }

    @Test func cancellationDuringPartialWriteDoesNotSendAnotherChunk() async throws {
        defer { cleanup() }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        let server = try connectPeer(bindOnly: true)
        defer { close(server) }
        try #require(chmod(url.path, 0o600) == 0 && listen(server, 1) == 0)
        let client = MCPSocket(url: url)
        let payload = Data(repeating: 1, count: 512 * 1024)
        let call = Task.detached { await client.send(.call(name: "add_tasks", arguments: payload)) }
        defer { call.cancel() }
        var item = pollfd(fd: server, events: Int16(POLLIN), revents: 0)
        try #require(poll(&item, 1, 2000) == 1)
        let peer = accept(server, nil, nil)
        try #require(peer >= 0)
        defer { close(peer) }

        // Keep the receive buffer full until the sender is cancelled. Draining it
        // then wakes the blocked poll, which must not authorize another write.
        var buffer = [UInt8](repeating: 0, count: MCPFraming.frameLimit)
        let queued = recv(peer, &buffer, MCPFraming.frameLimit, MSG_PEEK)
        try #require(queued > 0 && queued < payload.count)
        call.cancel()
        let received = recv(peer, &buffer, MCPFraming.frameLimit, MSG_WAITALL)
        #expect(received == queued)
        #expect(await call.value == .failure(.unavailable))
    }

    @Test func largeTransferAndReplyLimit() async throws {
        defer { cleanup() }
        let server = MCPSocket(url: url)
        try server.start { request in
            guard case .call(_, let data) = request else { return .success(Data(count: MCPFraming.frameLimit)) }
            return .success(data)
        }
        defer { server.stop() }
        let data = Data(repeating: 1, count: 512 * 1024)
        let client = MCPSocket(url: url)
        #expect(await client.send(.call(name: "get_day", arguments: data)) == .success(data))
        #expect(await client.send(.list) == .failure(.tooLarge))
    }

    @Test func wrongPeerRejected() async throws {
        defer { cleanup() }
        let server = MCPSocket(url: url, acceptsUID: { _ in false })
        let client = MCPSocket(url: url)
        try server.start { _ in Issue.record("Unexpected dispatch"); return success }
        #expect(await client.send(.list) == .failure(.unavailable))
        server.stop()
        try client.start { _ in success }
        defer { client.stop() }
        #expect(await server.send(.list) == .failure(.unavailable))
        #expect(await MCPSocket(url: url).send(.list) == success)
    }

    @Test func oversizedOrStalledPeerCannotBlockNextRequest() async throws {
        defer { cleanup() }
        let server = MCPSocket(url: url), calls = Mutex(0)
        try server.start { _ in calls.withLock { $0 += 1 }; return success }
        defer { server.stop() }
        let stalled = try connectPeer(), oversized = try connectPeer()
        defer { close(stalled); close(oversized) }
        var chunk = [UInt8](repeating: 65, count: 8192)
        for _ in 0...MCPFraming.frameLimit / chunk.count {
            guard write(oversized, &chunk, 8192) == 8192 else { break }
        }
        let count = read(oversized, &chunk, 8192)
        #expect(count == 0 || (count < 0 && errno == ECONNRESET))
        #expect(await MCPSocket(url: url).send(.list) == success)
        #expect(calls.withLock { $0 } == 1)
    }

    @Test func cancellationReachesPendingHandler() async throws {
        defer { cleanup() }
        let server = MCPSocket(url: url)
        let started = Mutex(false), cancelled = Mutex(false)
        try server.start { _ in
            started.withLock { $0 = true }
            do { try await Task.sleep(for: .seconds(10)) }
            catch { cancelled.withLock { $0 = true } }
            return success
        }
        defer { server.stop() }
        let call = Task.detached { await MCPSocket(url: url).send(.list) }
        try await expectSignal(started)
        call.cancel()
        try await expectSignal(cancelled)
        _ = await call.value
    }

    private func expectSignal(_ flag: borrowing Mutex<Bool>) async throws {
        for _ in 0..<200 {
            if flag.withLock({ $0 }) { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting for signal")
    }

    private func connectPeer(bindOnly: Bool = false) throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: url.path.utf8) }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                let length = socklen_t(MemoryLayout<sockaddr_un>.size)
                return bindOnly ? bind(fd, $0, length) : connect(fd, $0, length)
            }
        }
        guard result == 0 else { close(fd); throw MCPFailure.unavailable }
        var seconds = timeval(tv_sec: 2, tv_usec: 0)
        for option in [SO_SNDTIMEO, SO_RCVTIMEO] {
            setsockopt(fd, SOL_SOCKET, option, &seconds, socklen_t(MemoryLayout.size(ofValue: seconds)))
        }
        return fd
    }
}
