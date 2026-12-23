#if DEBUG
import AppKit
import NotchCore
import SwiftUI

extension MusicModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        let date = SnapshotScene.date
        func track(
            _ title: String, _ artist: String, duration: TimeInterval? = 247, elapsed: TimeInterval = 83,
            isPlaying: Bool = true, canSkip: Bool = true, canSeek: Bool = true
        ) -> NowPlayingState {
            NowPlayingState(
                title: title, artist: artist, duration: duration, elapsed: elapsed, timestamp: date,
                isPlaying: isPlaying, canSkipForward: canSkip, canSkipBack: canSkip, allowsSeeking: canSeek)
        }
        let night = track(text("Night Drive", "ليالي القاهرة"), text("Amber Fields", "عمر خيرت"))
        let long = track(
            text(
                "A very long song title that goes on and on until there is no room left at all for it",
                "عنوان أغنية طويل جدًا لا ينتهي أبدًا ويستمر حتى لا يبقى له أي متسع على الإطلاق في أي مكان"),
            text(
                "An equally long artist name featuring several other people who also have long names",
                "اسم فنان طويل بالقدر نفسه بمشاركة عدة أشخاص آخرين أسماؤهم طويلة أيضًا"),
            isPlaying: false)
        let podcast = track(
            text("Episode 41: The deep sea", "الحلقة ٤١: أعماق البحار"), text("Field Notes", "دفتر الميدان"),
            duration: 4512, elapsed: 3725, canSkip: false, canSeek: false)
        let radio = track(
            text("Morning programme", "برنامج الصباح"), text("City Radio", "إذاعة المدينة"), duration: nil)

        let source = Source(
            name: text("Music", "الموسيقى"),
            icon: NSWorkspace.shared.icon(forFile: "/System/Applications/Music.app"))
        let art = fixtureArtwork()

        func music(
            _ track: NowPlayingState?, artwork: CGImage? = art, isUnavailable: Bool = false
        ) -> MusicModule {
            .fixture(
                context: context, track: track, artwork: track == nil ? nil : artwork,
                source: track == nil ? nil : source, isUnavailable: isUnavailable, date: date)
        }
        func tab(_ module: MusicModule) -> AnyView {
            let home = HomeModule(context: context, features: [module], fixedDate: date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .music)
        }
        func card(_ module: MusicModule) -> AnyView {
            let home = HomeModule(context: context, features: [module], fixedDate: date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .home)
        }

        /// The radio's page, card and pill in the state that `events` lead to.
        func station(_ events: [RadioState.Event], track: NowPlayingState? = nil) -> MusicModule {
            .fixture(context: context, track: track, page: .radio, radio: events, date: date)
        }
        let live: [RadioState.Event] = [.play, .started(attempt: 1)]
        // Every try fails, the first and the five after it.
        let gaveUp = [.play] + (1...5).flatMap { [RadioState.Event.failed(attempt: $0), .tick] }
            + [.failed(attempt: 6)]
        let offline = [.play, .network(isUp: false)] + gaveUp.dropFirst()
        func increasedContrast(_ name: String, _ view: AnyView) -> (name: String, view: AnyView) {
            let forced = ForcedAccessibility(increasedContrast: true)
            return ("contrast-\(name)", AnyView(view.environment(\.forcedAccessibility, forced)))
        }

        return [
            ("radio-tab-off", tab(station([]))),
            ("radio-tab-connecting", tab(station([.play]))),
            ("radio-tab-live", tab(station(live))),
            ("radio-tab-reconnecting", tab(station([.play, .failed(attempt: 1)]))),
            ("radio-tab-adhan", tab(station([.play, .adhanBegan]))),
            ("radio-tab-offline", tab(station(offline))),
            ("radio-tab-unreachable", tab(station(gaveUp))),
            ("radio-card-live", card(station(live))),
            ("radio-card-connecting", card(station([.play]))),
            ("radio-card-offline", card(station(offline, track: night))),
            ("radio-pill-live", SnapshotScene.closed(context: context, modules: [station(live)])),
            ("radio-pill-unreachable", SnapshotScene.closed(context: context, modules: [station(gaveUp)])),
            increasedContrast("radio-tab-live", tab(station(live))),
            increasedContrast("radio-tab-offline", tab(station(offline))),
            increasedContrast("radio-card-live", card(station(live))),
            increasedContrast("music-tab-playing", tab(music(night))),
            ("music-tab-playing", tab(music(night))),
            ("music-tab-paused-long", tab(music(long))),
            ("music-tab-no-artwork", tab(music(night, artwork: nil))),
            ("music-tab-hour-limited", tab(music(podcast))),
            ("music-tab-live", tab(music(radio))),
            ("music-tab-empty", tab(music(nil))),
            ("music-tab-unavailable", tab(music(nil, isUnavailable: true))),
            ("music-card", card(music(night))),
            ("music-card-long", card(music(long, artwork: nil))),
            ("music-pill-playing", SnapshotScene.closed(context: context, modules: [music(night)])),
            ("music-pill-paused", SnapshotScene.closed(context: context, modules: [music(long, artwork: nil)])),
        ]
    }

    /// Stands for a cover: a low sun over dark water.
    static func fixtureArtwork() -> CGImage? {
        let side = MusicArtwork.pixels
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let unit = CGFloat(side) / 8
        func fill(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ rect: CGRect, round: Bool = false) {
            context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
            if round { context.fillEllipse(in: rect) } else { context.fill(rect) }
        }
        fill(0.16, 0.27, 0.36, CGRect(x: 0, y: 0, width: side, height: side))
        fill(0.93, 0.78, 0.55, CGRect(x: 4 * unit, y: 3 * unit, width: 3 * unit, height: 3 * unit), round: true)
        fill(0.07, 0.13, 0.19, CGRect(x: 0, y: 0, width: CGFloat(side), height: 3.6 * unit))
        for line in 0..<3 {
            let width = CGFloat(3 - line) * unit
            fill(0.55, 0.47, 0.36, CGRect(
                x: 5.5 * unit - width / 2, y: CGFloat(3 - line) * unit, width: width, height: unit / 8))
        }
        return context.makeImage()
    }
}
#endif
