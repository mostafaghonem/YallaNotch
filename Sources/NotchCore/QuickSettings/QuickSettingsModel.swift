import Foundation
import Observation

/// What the quick settings tab shows and does. The system is behind the four protocols.
@MainActor
@Observable
public final class QuickSettingsModel {
    /// Actions wait this long after the panel is told to close, so that it is out of the picture.
    public static let actionDelay = Duration.milliseconds(300)
    /// How often, and how far apart, a change is read back before it counts as not taken.
    static let readBackTries = 20
    static let readBackInterval = Duration.milliseconds(100)

    public private(set) var keepAwake: KeepAwake
    private var readings: [QuickTile: ToggleReading] = [:]
    private var notes: [QuickTile: TileNote] = [:]
    private var busy: Set<QuickTile> = []

    @ObservationIgnored private let sound: any SoundSystem
    @ObservationIgnored private let mute: SoundMute
    @ObservationIgnored private let desktop: any DesktopSettings
    @ObservationIgnored private let sleep: any SleepBlocking
    @ObservationIgnored private let actions: any QuickActions
    @ObservationIgnored private let store: KeepAwakeStore
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let pause: @Sendable (Duration) async -> Void
    @ObservationIgnored private let closePanel: () -> Void
    @ObservationIgnored private let setPinned: (Bool) -> Void
    @ObservationIgnored private var isShown = false
    @ObservationIgnored private var allowPin = AllowPin()
    @ObservationIgnored private var pinEnd: Task<Void, Never>?
    @ObservationIgnored private var sleepEnd: Task<Void, Never>?

    public init(
        sound: any SoundSystem, desktop: any DesktopSettings, sleep: any SleepBlocking,
        actions: any QuickActions, defaults: UserDefaults, now: @escaping () -> Date,
        pause: @escaping @Sendable (Duration) async -> Void,
        closePanel: @escaping () -> Void, setPinned: @escaping (Bool) -> Void
    ) {
        self.sound = sound
        mute = SoundMute(system: sound, volumes: MicrophoneVolumeStore(defaults: defaults))
        self.desktop = desktop
        self.sleep = sleep
        self.actions = actions
        store = KeepAwakeStore(defaults: defaults)
        self.now = now
        self.pause = pause
        self.closePanel = closePanel
        self.setPinned = setPinned
        keepAwake = KeepAwake(choice: store.choice)
    }

    public func reading(_ tile: QuickTile) -> ToggleReading {
        tile == .keepAwake ? ToggleReading(keepAwake.isOn) : readings[tile] ?? .unknown
    }

    public func note(_ tile: QuickTile) -> TileNote? { notes[tile] }

    /// A click is being carried out.
    public func isBusy(_ tile: QuickTile) -> Bool { busy.contains(tile) }

    // MARK: The tab

    /// Reads everything, and listens until `hidden()`.
    public func shown() {
        isShown = true
        // A refusal stays said until macOS says otherwise; the rest was about an old click.
        notes = notes.filter { $0.value == .refused }
        expireIfDue()
        refresh()
        sound.watch { [weak self] in self?.refresh() }
        desktop.watch { [weak self] in self?.refresh() }
    }

    public func hidden() {
        isShown = false
        sound.stopWatching()
        desktop.stopWatching()
        updatePin { $0.hidden() }
    }

    /// For quitting.
    public func stop() {
        hidden()
        sleepEnd?.cancel()
        keepAwake.turnOff()
        sleep.release()
    }

    public func refresh() {
        QuickTile.allCases.forEach(read)
    }

    /// Takes back a refusal that no longer holds, after the user has been to System Settings.
    public func checkRefusals() async {
        guard notes.values.contains(.refused), await desktop.permission() != .refused else { return }
        notes = notes.filter { $0.value != .refused }
    }

    private func read(_ tile: QuickTile) {
        let reading: ToggleReading
        if let side = tile.soundSide {
            reading = mute.reading(side)
        } else if let setting = tile.desktopSetting {
            reading = ToggleReading(desktop.value(setting))
        } else {
            return
        }
        guard readings[tile] != reading else { return }
        readings[tile] = reading
        // What was said about a click is out of date once the state moves by itself.
        if !busy.contains(tile), notes[tile] != .refused { notes[tile] = nil }
    }

    // MARK: Switches

    /// Turns a switch the other way. The new state shows only when it has been read back.
    public func toggle(_ tile: QuickTile) async {
        if tile == .keepAwake { return toggleKeepAwake() }
        guard !busy.contains(tile), let isOn = reading(tile).isOn else { return }
        busy.insert(tile)
        defer { busy.remove(tile) }
        notes[tile] = nil
        let target = !isOn
        if let side = tile.soundSide {
            guard mute.set(target, side: side) else {
                notes[tile] = .didNotTake
                return read(tile)
            }
        } else if let setting = tile.desktopSetting {
            switch await send(setting, target) {
            case .sent: break
            case .refused: notes[tile] = .refused
            case .noAnswer: notes[tile] = .noAnswer
            case .failed: notes[tile] = .didNotTake
            }
            if notes[tile] != nil {
                read(tile)
                // A change that landed although no answer said so.
                if reading(tile).isOn == target { notes[tile] = nil }
                return
            }
        }
        for attempt in 1...Self.readBackTries {
            read(tile)
            if reading(tile).isOn == target { return }
            if attempt < Self.readBackTries { await pause(Self.readBackInterval) }
        }
        notes[tile] = .didNotTake
    }

    /// Holds the panel while macOS may ask, because its question takes the pointer away.
    private func send(_ setting: DesktopSetting, _ value: Bool) async -> SendResult {
        let permission = await desktop.permission()
        if permission == .refused { return .refused }
        let mayAsk = permission != .granted && isShown
        if mayAsk { updatePin { $0.asked() } }
        let result = await desktop.set(setting, to: value)
        if mayAsk {
            let now = now()
            updatePin { $0.answered(granted: result != .refused, now: now) }
        }
        return result
    }

    private func updatePin(_ change: (inout AllowPin) -> Void) {
        let wasHeld = allowPin.isHeld
        change(&allowPin)
        if allowPin.isHeld != wasHeld { setPinned(allowPin.isHeld) }
        pinEnd?.cancel()
        guard let deadline = allowPin.deadline else { return }
        let wait = Duration.seconds(max(0, deadline.timeIntervalSince(now())))
        pinEnd = Task { [weak self, pause] in
            await pause(wait)
            guard !Task.isCancelled, let self else { return }
            let now = self.now()
            updatePin { $0.deadlineReached(now: now) }
        }
    }

    // MARK: Don't Sleep

    public func toggleKeepAwake() {
        var next = keepAwake
        next.toggle(now: now())
        apply(next)
    }

    public func turnOffKeepAwake() {
        var next = keepAwake
        next.turnOff()
        apply(next)
    }

    /// Turns it on for `choice`, and remembers the choice.
    public func choose(_ choice: KeepAwake.Choice) {
        store.save(choice)
        var next = keepAwake
        next.choose(choice, now: now())
        apply(next)
    }

    /// Lets the assertion go at the end. Call it also after a wake and a change of the clock. A clock
    /// set back is clamped first, and the clamped end is kept, so that the tile and the header agree.
    public func expireIfDue() {
        var next = keepAwake
        let now = now()
        next.clamp(now: now)
        if next.expire(now: now) {
            apply(next)
        } else {
            keepAwake = next
            scheduleEnd()
        }
    }

    private func apply(_ next: KeepAwake) {
        var next = next
        notes[.keepAwake] = nil
        if !next.isOn {
            sleep.release()
        } else if !sleep.hold() {
            next.turnOff()
            notes[.keepAwake] = .didNotTake
        }
        keepAwake = next
        scheduleEnd()
    }

    /// One wake-up at the end, also with the panel closed. Nothing ticks.
    private func scheduleEnd() {
        sleepEnd?.cancel()
        guard let left = keepAwake.timeLeft(now: now()) else { return }
        let wait = Duration.seconds(left)
        sleepEnd = Task { [weak self, pause] in
            await pause(wait)
            guard !Task.isCancelled else { return }
            self?.expireIfDue()
        }
    }

    // MARK: Actions

    /// Closes the panel, then acts. The task goes on when the tab is gone.
    @discardableResult
    public func perform(_ action: QuickAction) -> Task<Void, Never> {
        closePanel()
        let actions = actions
        return Task { [pause] in
            await pause(Self.actionDelay)
            actions.run(action)
        }
    }
}
