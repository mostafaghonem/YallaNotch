import Foundation
import NotchCore

/// Keeps the stream running while the app does, and restarts it when it fails. Event driven:
/// while nothing changes, nothing runs.
final class NowPlayingClient {
    enum Update: Equatable {
        /// Nil when nothing is playing.
        case playing(NowPlayingState?)
        /// The adapter kept failing and is no longer tried.
        case unavailable
    }

    private let commands: AdapterCommands?
    private let changed: (Update) -> Void
    private var policy = RestartPolicy()
    private var process: AdapterProcess?
    private var task: Task<Void, Never>?

    /// Nil `commands` means the adapter is not in the app.
    init(commands: AdapterCommands?, changed: @escaping (Update) -> Void) {
        self.commands = commands
        self.changed = changed
    }

    /// The adapter as `bundle.sh` puts it in the app.
    static func bundledCommands(in bundle: Bundle = .main) -> AdapterCommands? {
        guard let script = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl"),
            let framework = bundle.privateFrameworksURL?.appending(path: "MediaRemoteAdapter.framework"),
            FileManager.default.fileExists(atPath: framework.path(percentEncoded: false))
        else { return nil }
        return AdapterCommands(
            script: script.path(percentEncoded: false), framework: framework.path(percentEncoded: false))
    }

    func start() {
        guard task == nil else { return }
        guard let commands else {
            changed(.unavailable)
            return
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                let started = ContinuousClock.now
                await self?.read(commands.stream)
                guard !Task.isCancelled, let self else { return }
                changed(.playing(nil))
                let ran = started.duration(to: .now) / .seconds(1)
                guard let delay = policy.delayAfterFailure(ranFor: ran) else {
                    changed(.unavailable)
                    return
                }
                try? await Task.sleep(for: .seconds(delay))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        process?.close()
        process = nil
    }

    /// Forgets the failures and tries again.
    func retry() {
        stop()
        policy.reset()
        changed(.playing(nil))
        start()
    }

    func send(_ command: MediaCommand) {
        if let commands { AdapterProcess.perform(commands.send(command)) }
    }

    func seek(to position: TimeInterval) {
        if let commands { AdapterProcess.perform(commands.seek(to: position)) }
    }

    /// Returns when the stream ends, which it does only by failing or being stopped.
    private func read(_ command: AdapterCommand) async {
        guard let process = try? AdapterProcess(command) else { return }
        self.process = process
        let decoder = StreamDecoder()
        for await chunk in process.output {
            for state in await decoder.states(after: chunk, now: Date()) {
                guard !Task.isCancelled else { return }
                changed(.playing(state))
            }
        }
        process.close()
    }
}

/// Lines carry artwork and run to hundreds of kilobytes, so they are read off the main thread.
private actor StreamDecoder {
    private var splitter = LineSplitter()
    private var reducer = NowPlayingReducer()

    func states(after chunk: Data, now: Date) -> [NowPlayingState?] {
        splitter.append(chunk).compactMap { line -> NowPlayingState?? in
            reducer.apply(line, now: now) ? .some(reducer.state) : nil
        }
    }
}
