#if DEBUG
import NotchCore
import SwiftUI

extension HomeModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        func tab(_ id: ModuleID, _ symbol: String, card: AnyView? = nil, badge: Int? = nil) -> SampleModule {
            SampleModule(
                id, tab: ModuleTab(symbol: symbol, titleKey: "tab.title", table: "Home"), badge: badge,
                homeCard: card)
        }
        let musicCard = AnyView(SampleMusicCard(
            title: text("Night Drive", "ليالي القاهرة"), artist: text("Amber Fields", "عمر خيرت")))
        let timerCard = AnyView(SampleTimerCard(label: text("Focus", "تركيز"), seconds: 1472))
        let eventCard = AnyView(SampleEventCard(
            title: text("Design review", "مراجعة التصميم"),
            time: text("11:00 – 11:30", "١١:٠٠ – ١١:٣٠"),
            countdown: text("in 18 min", "بعد ١٨ دقيقة")))
        let battery = SampleModule(.battery, headerAccessory: AnyView(Label(
            0.82.formatted(.percent.locale(context.l10n.locale)), systemImage: "battery.75percent")))

        func home(_ features: [any NotchModule], geometry: NotchGeometry = SnapshotScene.notched) -> AnyView {
            let home = HomeModule(context: context, features: features, fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(
                context: context, modules: [home] + features, tab: .home, geometry: geometry)
        }
        /// All six tabs, with cards on the first `cards` of music, timer and calendar.
        func features(cards: Int) -> [any NotchModule] {
            [
                tab(.music, "music.note", card: cards > 0 ? musicCard : nil),
                tab(.timer, "timer", card: cards > 1 ? timerCard : nil),
                tab(.calendar, "calendar", card: cards > 2 ? eventCard : nil),
                tab(.tray, "tray", badge: 3),
                tab(.camera, "web.camera"),
                battery,
            ]
        }
        let wide = [
            tab(.music, "music.note", card: AnyView(SampleMusicCard(
                title: text("A very long song title that goes on", "عنوان أغنية طويل جدًا لا ينتهي أبدًا"),
                artist: text("An equally long artist name", "اسم فنان طويل بالقدر نفسه")))),
            tab(.timer, "timer", card: AnyView(SampleEventCard(
                title: text("Quarterly planning with the whole team", "التخطيط الفصلي مع الفريق بأكمله"),
                time: text("12:00 – 13:30", "١٢:٠٠ – ١٣:٣٠"), countdown: text("in 1 hr", "بعد ساعة")))),
            tab(.calendar, "calendar", card: eventCard),
        ]

        return [
            ("home-0-cards", home(features(cards: 0))),
            ("home-1-card", home(features(cards: 1))),
            ("home-2-cards", home(features(cards: 2))),
            ("home-3-cards", home(features(cards: 3))),
            ("home-too-wide", home(wide)),
            ("home-no-notch", home(features(cards: 2), geometry: SnapshotScene.plain)),
            ("home-shipping", home([])),
        ]
    }
}
#endif
