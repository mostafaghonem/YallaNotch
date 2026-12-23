import NotchCore
import SwiftUI

extension QuickSettingsModule {
    func text(_ key: String, _ args: CVarArg...) -> String {
        // The strings here take one argument at most.
        args.first.map { l10n(key, table: "QuickSettings", $0) } ?? l10n(key, table: "QuickSettings")
    }

    func name(of tile: QuickTile) -> String {
        text("tile.\(tile.rawValue)")
    }

    /// A whole number of minutes, rounded up, such as "42 min" or "1 hr, 5 min".
    func length(_ seconds: TimeInterval) -> String {
        let minutes = (seconds / 60).rounded(.up)
        return Duration.seconds(minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated).locale(l10n.locale))
    }

    func title(of choice: KeepAwake.Choice) -> String {
        choice.duration.map(length) ?? text("keepAwake.untilOff")
    }

    /// The state of a switch in words.
    func state(of tile: QuickTile, timeZone: TimeZone) -> String {
        if model.isBusy(tile) { return text("state.working") }
        switch model.note(tile) {
        case .didNotTake: return text("state.didNotTake")
        case .refused: return text("state.refused")
        case .noAnswer: return text("state.noAnswer")
        case nil: break
        }
        switch model.reading(tile) {
        case .unknown: return text("state.unknown")
        case .unavailable(.noOutput): return text("state.noOutput")
        case .unavailable(.noMicrophone): return text("state.noMicrophone")
        case .unavailable(.cannotMute): return text("state.cannotMute")
        case .off: return text("state.off")
        case .on:
            guard tile == .keepAwake else { return text("state.on") }
            guard let end = model.keepAwake.end else { return text("state.onUntilOff") }
            var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: l10n.locale)
            style.timeZone = timeZone
            return text("state.onUntil", end.formatted(style))
        }
    }
}

extension QuickTile {
    var symbol: String {
        switch self {
        case .keepAwake: "mug.fill"
        case .darkMode: "moon.fill"
        case .muteSound: "speaker.slash.fill"
        case .muteMicrophone: "mic.slash.fill"
        case .hideDock: "dock.rectangle"
        case .screenshot: "camera.viewfinder"
        case .displayOff: "display"
        case .screenSaver: "sparkles.tv"
        }
    }
}
