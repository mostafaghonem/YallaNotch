import NotchCore
import SwiftUI

enum SettingsPane: String, CaseIterable {
    case general, appearance, activities, prayer, connections, about
}

/// The six panes. System controls and system colours throughout.
struct SettingsView: View {
    static let size = CGSize(width: 520, height: 460)

    let settings: AppSettings
    let l10n: L10n
    let login: LaunchAtLogin
    @Bindable var pane: SettingsWindow.PaneSelection
    let canPlay: @Sendable (Data) async -> Bool

    let connection: MCPConnection
    let executable: URL?

    var body: some View {
        VStack(spacing: 0) {
            // In the window, not in its toolbar: a toolbar does not turn round for Arabic when
            // the app's language is not the system's.
            PaneSwitcher(
                pane: $pane.pane,
                titles: SettingsPane.allCases.map { l10n("pane.\($0.rawValue)", table: "Settings") },
                label: l10n("pane.label", table: "Settings"), direction: l10n.layoutDirection)
                .fixedSize()
                .padding(.top, 12)
            content(pane.pane)
                .formStyle(.grouped)
                .frame(maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.locale, l10n.locale)
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    @ViewBuilder
    private func content(_ pane: SettingsPane) -> some View {
        switch pane {
        case .general: GeneralPane(settings: settings, l10n: l10n, login: login)
        case .appearance: AppearancePane(settings: settings, l10n: l10n)
        case .activities: ActivitiesPane(settings: settings, l10n: l10n)
        case .prayer: PrayerPane(
                settings: settings, l10n: l10n, canPlay: canPlay, timesBecameKey: self.pane.timesBecameKey)
        case .connections: ConnectionsPane(connection: connection, l10n: l10n, executable: executable)
        case .about: AboutPane(l10n: l10n)
        }
    }
}
