#if DEBUG
import NotchCore
import SwiftUI

/// Scenes with cards, tabs and a closed state, once more with Increase Contrast on, and in glass
/// with Reduce Transparency.
enum AccessibilitySnapshots: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        let scenes = (HomeModule.snapshots(context: context) + TimerModule.snapshots(context: context)
            + ShellSnapshots.snapshots(context: context) + QuickSettingsModule.snapshots(context: context)
            + BatteryModule.snapshots(context: context) + LinksModule.snapshots(context: context)
            + PrayerModule.snapshots(context: context) + TrayModule.snapshots(context: context))
            .filter { shown.contains($0.name) }
        func forced(_ prefix: String, _ accessibility: ForcedAccessibility) -> [(name: String, view: AnyView)] {
            scenes.map {
                ("\(prefix)-\($0.name)", AnyView($0.view.environment(\.forcedAccessibility, accessibility)))
            }
        }
        var all = forced("contrast", ForcedAccessibility(increasedContrast: true))
        if context.settings.theme == .glass {
            all += forced("reduced", ForcedAccessibility(reducedTransparency: true))
        }
        return all
    }

    private static let shown: Set<String> = [
        "home-real", "home-real-long", "timer-running", "pomodoro-focus", "timer-pill", "inner-tabs",
        "quick-on", "quick-choices", "quick-refused", "quick-no-devices", "quick-header-battery",
        "alert-charging", "alert-low-battery", "alert-timer", "battery-alert-charging", "battery-alert-very-low",
        "links-alert", "prayer-alert", "tray-airdrop-sent-2",
    ]
}
#endif
