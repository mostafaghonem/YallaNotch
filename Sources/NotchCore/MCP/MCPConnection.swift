import Foundation
import Observation

public enum MCPStatus: Sendable {
    case off, ready, failed
}

@MainActor @Observable
public final class MCPConnection {
    public private(set) var status: MCPStatus = .off
    private let settings: AppSettings
    private let listen: (@escaping MCPHandler) throws -> Void
    private let close: () -> Void
    private let perform: (MCPCommand) throws -> MCPReply
    private let clearAlerts: () -> Void
    @ObservationIgnored private var generation: UUID?

    public init(
        settings: AppSettings, listen: @escaping (@escaping MCPHandler) throws -> Void,
        close: @escaping () -> Void, perform: @escaping (MCPCommand) throws -> MCPReply,
        clearAlerts: @escaping () -> Void
    ) {
        self.settings = settings
        self.listen = listen
        self.close = close
        self.perform = perform
        self.clearAlerts = clearAlerts
    }

    public func start() {
        guard settings.mcpEnabled, generation == nil else { return }
        let token = UUID()
        generation = token
        do {
            try listen { [weak self] request in
                await self?.handle(request, token: token) ?? .failure(.unavailable)
            }
            status = .ready
        } catch {
            stop()
            settings.mcpEnabled = false
            status = .failed
        }
    }

    public func setEnabled(_ on: Bool) {
        settings.mcpEnabled = on
        if on {
            start()
        } else {
            stop()
            clearAlerts()
        }
    }

    public func stop() {
        let listening = generation != nil
        generation = nil
        status = .off
        if listening { close() }
    }

    private func handle(_ request: MCPRequest, token: UUID) -> MCPReply {
        func authorized() -> Bool {
            generation == token && settings.mcpEnabled && status == .ready && !Task.isCancelled
        }
        guard authorized() else { return .failure(.unavailable) }
        do {
            switch request {
            case .list:
                return .success(try MCPTools.schemas())
            case .call(let name, let arguments):
                let command = try MCPTools.decode(name: name, arguments: arguments)
                // A peer can disconnect during decoding. Stay synchronous through dispatch.
                guard authorized() else { return .failure(.unavailable) }
                return try perform(command)
            }
        } catch {
            return .failure(error as? MCPFailure ?? .unavailable)
        }
    }
}
