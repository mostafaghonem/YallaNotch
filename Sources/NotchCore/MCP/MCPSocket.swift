import Darwin
import Foundation
import Synchronization

public typealias MCPHandler = @Sendable (MCPRequest) async -> MCPReply

// Private to the helper and app. Never accept an ingress time from MCP JSON.
private struct Envelope: Codable {
    let request: MCPRequest
    let receivedAt: UInt64
}

public final class MCPSocket: Sendable {
    private let path: String
    private var directory: String { (path as NSString).deletingLastPathComponent }
    private let acceptsUID: @Sendable (uid_t) -> Bool
    private let workers = DispatchQueue(label: "MCP.peers", attributes: .concurrent)
    private let clients = Mutex(0)
    private let listener = Mutex<Listener?>(nil)

    public convenience init(url: URL) {
        self.init(url: url, acceptsUID: { $0 == geteuid() })
    }

    init(url: URL, acceptsUID: @escaping @Sendable (uid_t) -> Bool) {
        path = url.path
        self.acceptsUID = acceptsUID
    }

    public static func endpoint(bundleID: String) throws -> URL {
        let directory: String
        switch bundleID {
        case "com.mostafaghonem.yallanotch": directory = "yn"
        case "com.mostafaghonem.yallanotch.dev": directory = "yn-dev"
        default: throw MCPFailure.unavailable
        }
        var root = [CChar](repeating: 0, count: Int(PATH_MAX))
        let count = confstr(_CS_DARWIN_USER_TEMP_DIR, &root, root.count)
        guard count > 1, count <= root.count else { throw MCPFailure.unavailable }
        let temp = root.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        let url = URL(fileURLWithPath: temp, isDirectory: true)
            .appending(path: directory, directoryHint: .isDirectory)
            .appending(path: "mcp.sock", directoryHint: .notDirectory)
        try validatePath(url.path)
        return url
    }

    private struct Listener {
        let source: DispatchSourceRead
        let directoryFD: Int32
        let inode: ino_t
        var peers: [Int32: Peer] = [:]
    }

    public func start(_ handler: @escaping MCPHandler) throws {
        try start(onDirectoryLocked: { _ in }, handler)
    }

    func start(onDirectoryLocked: (Int32) -> Void, _ handler: @escaping MCPHandler) throws {
        try listener.withLock { current in
            guard current == nil else { throw MCPFailure.unavailable }
            try Self.validatePath(path)
            try checkDirectory(create: true)
            // A newly bound socket can refuse connections before listen().
            // Hold the directory lock across that window and through stop().
            let fd = try Self.makeSocket()
            let directoryFD = open(directory, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard directoryFD >= 0, flock(directoryFD, LOCK_EX | LOCK_NB) == 0 else {
                if directoryFD >= 0 { close(directoryFD) }
                close(fd)
                throw MCPFailure.unavailable
            }
            do {
                onDirectoryLocked(directoryFD)
                // A crash between bind and chmod may leave a socket in its
                // initial mode. Only stale recovery tolerates that mode.
                if let inode = try socketInode(checkMode: false) {
                    let probe = try Self.makeSocket()
                    defer { close(probe) }
                    guard try Self.address(path, { connect(probe, $0, $1) }) == -1,
                          errno == ECONNREFUSED, try socketInode(checkMode: false) == inode,
                          unlink(path) == 0 else { throw MCPFailure.unavailable }
                }
                guard try Self.address(path, { bind(fd, $0, $1) }) == 0,
                      let inode = try socketInode(checkMode: false) else { throw MCPFailure.unavailable }
                guard chmod(path, 0o600) == 0, listen(fd, 8) == 0 else {
                    removeSocket(inode)
                    throw MCPFailure.unavailable
                }
                let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: workers)
                let startedAt = mach_continuous_time()
                source.setEventHandler { [weak self] in self?.acceptPeer(fd, startedAt: startedAt, handler) }
                source.setCancelHandler { close(fd) }
                current = Listener(source: source, directoryFD: directoryFD, inode: inode)
                source.activate()
            } catch {
                Self.releaseDirectoryLock(directoryFD)
                close(fd)
                throw error
            }
        }
    }

    private static func releaseDirectoryLock(_ fd: Int32) {
        // A concurrent spawn can briefly retain the same open file description
        // even with O_CLOEXEC. Unlock before close so restart need not wait for exec.
        while flock(fd, LOCK_UN) == -1 && errno == EINTR {}
        close(fd)
    }

    private func acceptPeer(_ fd: Int32, startedAt: UInt64, _ handler: @escaping MCPHandler) {
        listener.withLock { current in
            guard let live = current, live.source.handle == UInt(fd) else { return }
            let socket = accept(fd, nil, nil)
            guard socket >= 0 else { return }
            guard live.peers.count < 8, Self.configure(socket), verify(socket) else {
                close(socket)
                return
            }
            let peer = Peer()
            current?.peers[socket] = peer
            workers.async { [self] in
                defer {
                    listener.withLock { $0?.peers[socket] = nil }
                    close(socket)
                }
                try? peer.serve(socket, startedAt: startedAt, handler)
            }
        }
    }

    public func stop() {
        let stopped = listener.withLock { current -> Listener? in
            guard let live = current else { return nil }
            current = nil
            live.source.cancel()
            for fd in live.peers.keys { shutdown(fd, SHUT_RDWR) }
            removeSocket(live.inode)
            Self.releaseDirectoryLock(live.directoryFD)
            return live
        }
        // Task cancellation may synchronously run user cancellation handlers.
        stopped?.peers.values.forEach { $0.cancel() }
    }

    deinit { stop() }

    public func send(_ request: MCPRequest) async -> MCPReply {
        await send(request, receivedAt: mach_continuous_time())
    }

    func send(_ request: MCPRequest, receivedAt: UInt64) async -> MCPReply {
        guard clients.withLock({ count in
            guard count < 8 else { return false }
            count += 1
            return true
        }) else { return .failure(.unavailable) }
        defer { clients.withLock { $0 -= 1 } }
        let peer = Peer()
        let envelope = Envelope(request: request, receivedAt: receivedAt)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                workers.async { [self] in
                    continuation.resume(returning: exchange(envelope, peer))
                }
            }
        } onCancel: { peer.cancel() }
    }

    private func exchange(_ envelope: Envelope, _ peer: Peer) -> MCPReply {
        var sentMutation = false
        do {
            try checkDirectory(create: false)
            guard try socketInode() != nil else { throw MCPFailure.unavailable }
            let fd = try Self.makeSocket()
            defer { close(fd) }
            guard try Self.address(path, { connect(fd, $0, $1) }) == 0, verify(fd)
            else { throw MCPFailure.unavailable }
            try peer.writeFrame(envelope, fd)
            if case .call(let name, _) = envelope.request { sentMutation = name != "get_day" }
            return try peer.readFrame(fd)
        } catch {
            if sentMutation { return .failure(.outcomeUnknown) }
            return .failure(error as? MCPFailure ?? .unavailable)
        }
    }

    private func verify(_ fd: Int32) -> Bool {
        var uid: uid_t = 0, gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && acceptsUID(uid)
    }

    private func checkDirectory(create: Bool) throws {
        if create, mkdir(directory, 0o700) != 0, errno != EEXIST { throw MCPFailure.unavailable }
        var info = stat()
        guard lstat(directory, &info) == 0, info.st_uid == geteuid(),
              info.st_mode == S_IFDIR | 0o700 else { throw MCPFailure.unavailable }
    }

    private func socketInode(checkMode: Bool = true) throws -> ino_t? {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw MCPFailure.unavailable
        }
        guard info.st_uid == geteuid(), info.st_mode & S_IFMT == S_IFSOCK,
              !checkMode || info.st_mode == S_IFSOCK | 0o600 else { throw MCPFailure.unavailable }
        return info.st_ino
    }

    private func removeSocket(_ inode: ino_t) {
        if (try? socketInode(checkMode: false)) == inode { unlink(path) }
    }

    private static func makeSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw MCPFailure.unavailable }
        guard configure(fd) else { close(fd); throw MCPFailure.unavailable }
        return fd
    }

    private static func configure(_ fd: Int32) -> Bool {
        var flag: Int32 = 1
        return fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 && fcntl(fd, F_SETFL, O_NONBLOCK) == 0
            && setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &flag, socklen_t(MemoryLayout<Int32>.size)) == 0
    }

    private static func validatePath(_ path: String) throws {
        guard path.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path),
              !path.utf8.contains(0) else { throw MCPFailure.unavailable }
    }

    private static func address(_ path: String, _ action: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        try validatePath(path)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                action($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }
}

// One worker owns the descriptor through close. Cancellation never closes an fd
// behind its owner. Poll in short slices to notice cancellation and disconnects.
private final class Peer: Sendable {
    private let deadline = DispatchTime.now() + 5
    private let cancelled = Mutex(false)
    private let task = Mutex<Task<Void, Never>?>(nil)
    private let reply = Mutex<MCPReply?>(nil)

    func cancel() {
        cancelled.withLock { $0 = true }
        task.withLock { $0 }?.cancel()
    }

    func serve(_ fd: Int32, startedAt: UInt64, _ handler: @escaping MCPHandler) throws {
        defer { cancel() }
        let envelope: Envelope = try readFrame(fd)
        guard try !ready(fd, POLLIN, timeout: 0) else { throw MCPFailure.unavailable }
        // Queued helper work can arrive after disable and re-enable, before
        // it ever held a generation token from the previous listener.
        guard envelope.receivedAt >= startedAt, envelope.receivedAt <= mach_continuous_time() else {
            return try writeFrame(MCPReply.failure(.unavailable), fd)
        }
        task.withLock { pending in
            pending = Task.detached { [self] in
                guard !cancelled.withLock({ $0 }) else { return }
                let result = await handler(envelope.request)
                reply.withLock { $0 = result }
            }
        }
        while true {
            if let result = reply.withLock({ $0 }) {
                do { try writeFrame(result, fd) }
                catch MCPFailure.tooLarge { try writeFrame(MCPReply.failure(.tooLarge), fd) }
                return
            }
            // No more input is valid after the request. EOF also signals cancellation.
            guard try !ready(fd, POLLIN) else { throw MCPFailure.unavailable }
        }
    }

    private func checkActive() throws {
        guard DispatchTime.now() < deadline, !cancelled.withLock({ $0 }) else { throw MCPFailure.unavailable }
    }

    private func ready(_ fd: Int32, _ events: Int32, timeout: Int32 = 10) throws -> Bool {
        try checkActive()
        var item = pollfd(fd: fd, events: Int16(events), revents: 0)
        let result = poll(&item, 1, timeout)
        guard result >= 0 || errno == EINTR else { throw MCPFailure.unavailable }
        try checkActive()
        return result > 0
    }

    func readFrame<T: Decodable>(_ fd: Int32) throws -> T {
        var framing = MCPFraming(limit: MCPFraming.frameLimit)
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            guard try ready(fd, POLLIN) else { continue }
            let count = read(fd, &buffer, 8192)
            if count < 0, errno == EAGAIN || errno == EINTR { continue }
            guard count > 0 else { throw MCPFailure.unavailable }
            let lines = try framing.feed(Data(buffer.prefix(count)))
            if let line = lines.first {
                guard lines.count == 1, buffer[count - 1] == 10 else { throw MCPFailure.invalidInput }
                return try JSONDecoder().decode(T.self, from: line)
            }
        }
    }

    func writeFrame<T: Encodable>(_ value: T, _ fd: Int32) throws {
        var bytes = try JSONEncoder().encode(value)
        guard bytes.count <= MCPFraming.frameLimit else { throw MCPFailure.tooLarge }
        bytes.append(10)
        try bytes.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                guard try ready(fd, POLLOUT) else { continue }
                let count = write(fd, raw.baseAddress!.advanced(by: offset), raw.count - offset)
                if count < 0, errno == EAGAIN || errno == EINTR { continue }
                guard count > 0 else { throw MCPFailure.unavailable }
                offset += count
            }
        }
    }
}
