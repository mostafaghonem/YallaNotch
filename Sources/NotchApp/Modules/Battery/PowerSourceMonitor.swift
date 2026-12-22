import IOKit.ps
import NotchCore

/// Calls `changed` on the main actor whenever IOKit says the power sources changed. Nothing polls.
final class PowerSourceMonitor {
    private let changed: () -> Void
    private var source: CFRunLoopSource?

    init(changed: @escaping () -> Void) {
        self.changed = changed
    }

    static func read() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        // The descriptions belong to `info`, so they are not retained here.
        return BatteryState(powerSources: list.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        })
    }

    func start() {
        guard source == nil else { return }
        // Unretained: `deinit` removes the source, so no callback can outlive this object.
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let new = IOPSNotificationCreateRunLoopSource(powerSourcesChanged, context)?.takeRetainedValue()
        else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), new, .commonModes)
        source = new
    }

    func stop() {
        if let source { CFRunLoopSourceInvalidate(source) }
        source = nil
    }

    fileprivate func notify() {
        changed()
    }

    isolated deinit {
        stop()
    }
}

/// IOKit's callback. It runs on the main run loop, where the source was added.
private nonisolated func powerSourcesChanged(_ context: UnsafeMutableRawPointer?) {
    guard let context else { return }
    let monitor = Unmanaged<PowerSourceMonitor>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated { monitor.notify() }
}
