import Foundation
import Testing
import NotchCore

@MainActor
struct MCPConnectionTests {
    private let suite = "mcp-tests-\(UUID().uuidString)"
    private let key = "settings.mcpEnabled"
    private let request = MCPRequest.call(name: "start_focus", arguments: Data(#"{"minutes":25}"#.utf8))

    @MainActor
    private final class Listener {
        var handlers: [MCPHandler] = []
        var closes = 0
        var clears = 0
        var calls: [MCPCommand] = []
        var fail = false

        func connection(_ settings: AppSettings) -> MCPConnection {
            MCPConnection(settings: settings, listen: {
                self.handlers.append($0)
                if self.fail { throw MCPFailure.unavailable }
            }, close: { self.closes += 1 }, perform: {
                self.calls.append($0)
                if $0 == .stop { throw MCPFailure.timerBusy }
                return .success(Data("{}".utf8))
            }, clearAlerts: { self.clears += 1 })
        }
    }

    @Test func revokedHandlersNeverRegainAccess() async throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let listener = Listener()
        let settings = AppSettings(defaults: defaults)
        let connection = listener.connection(settings)
        connection.start()
        #expect(listener.handlers.isEmpty && !settings.mcpEnabled)
        #expect(defaults.object(forKey: key) == nil)
        connection.setEnabled(true)
        let old = try #require(listener.handlers.first)
        let queued = Task { await old(request) }
        connection.setEnabled(false)
        #expect(listener.clears == 1 && listener.closes == 1)
        #expect(connection.status == .off && !settings.mcpEnabled)
        connection.setEnabled(true)
        #expect(await queued.value == .failure(.unavailable))
        #expect(await old(.list) == .failure(.unavailable))
        #expect(listener.calls.isEmpty)
        let live = try #require(listener.handlers.last)
        #expect(await live(request) == .success(Data("{}".utf8)))
        #expect(listener.calls == [.start(25)])
        connection.stop()
        #expect(await live(request) == .failure(.unavailable))
        #expect(listener.calls.count == 1 && settings.mcpEnabled)
    }

    @Test func failedBindStaysOff() async throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let listener = Listener()
        let settings = AppSettings(defaults: defaults)
        let connection = listener.connection(settings)
        listener.fail = true
        connection.setEnabled(true)
        #expect(connection.status == .failed && !settings.mcpEnabled)
        #expect(!AppSettings(defaults: defaults).mcpEnabled)
        let failed = try #require(listener.handlers.first)
        listener.fail = false
        connection.setEnabled(true)
        #expect(connection.status == .ready)
        #expect(await failed(request) == .failure(.unavailable))
        #expect(listener.calls.isEmpty)
    }

    @Test func relaunchRestoresOnlyExplicitConsent() throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let listener = Listener()
        for value: Any in [1, "true", false] {
            defaults.set(value, forKey: key)
            listener.connection(AppSettings(defaults: defaults)).start()
        }
        #expect(listener.handlers.isEmpty)
        let first = listener.connection(AppSettings(defaults: defaults))
        first.setEnabled(true)
        first.stop()
        let next = listener.connection(AppSettings(defaults: defaults))
        next.start()
        #expect(next.status == .ready && listener.handlers.count == 2)
        next.setEnabled(false)
        #expect(!AppSettings(defaults: defaults).mcpEnabled)
    }

    @Test func launchArgumentCannotGrantConsent() throws {
        final class Arguments: UserDefaults {
            override func object(forKey key: String) -> Any? { key == "settings.mcpEnabled" ? true : nil }
            override func volatileDomain(forName name: String) -> [String: Any] {
                name == UserDefaults.argumentDomain ? ["settings.mcpEnabled": true] : [:]
            }
        }
        let defaults = try #require(Arguments(suiteName: suite))
        #expect(!AppSettings(defaults: defaults).mcpEnabled)
    }

    @Test func cancelledCallbackNeverReachesActions() async throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let listener = Listener()
        let connection = listener.connection(AppSettings(defaults: defaults))
        connection.setEnabled(true)
        let live = try #require(listener.handlers.first)
        let cancelled = Task { await live(request) }
        cancelled.cancel()
        #expect(await cancelled.value == .failure(.unavailable))
        #expect(listener.calls.isEmpty)
    }

    @Test func malformedRequestNeverReachesActions() async throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let listener = Listener()
        let connection = listener.connection(AppSettings(defaults: defaults))
        connection.setEnabled(true)
        let live = try #require(listener.handlers.first)
        let invalid = MCPRequest.call(name: "start_focus", arguments: Data(#"{"minutes":4}"#.utf8))
        #expect(await live(invalid) == .failure(.invalidInput))
        #expect(try await live(.list) == .success(MCPTools.schemas()))
        #expect(listener.calls.isEmpty)
        #expect(await live(.call(name: "stop_focus", arguments: Data("{}".utf8))) == .failure(.timerBusy))
        #expect(listener.calls == [.stop])
    }
}
