import NotchCore
import SwiftUI

struct ActivitiesPane: View {
    let settings: AppSettings
    let l10n: L10n

    var body: some View {
        Form {
            Section {
                ForEach(PillKind.allCases, id: \.self) { kind in
                    row("pill.\(kind.rawValue)", isOn: Binding(
                        get: { settings.isOn(kind) }, set: { settings.set(kind, on: $0) }))
                }
            } header: {
                Text(text("activities.pills"))
            }
            Section {
                ForEach(AlertKind.allCases, id: \.self) { kind in
                    row("alert.\(kind.rawValue)", isOn: Binding(
                        get: { settings.isOn(kind) }, set: { settings.set(kind, on: $0) }))
                }
            } header: {
                Text(text("activities.alerts"))
            }
            Section {
                ForEach(ModuleID.hideableTabs, id: \.self) { tab in
                    Toggle(text("tab.\(tab.rawValue)"), isOn: Binding(
                        get: { settings.isShown(tab) }, set: { settings.set(tab, shown: $0) }))
                }
            } header: {
                Text(text("activities.tabs"))
            } footer: {
                Text(text("activities.tabs.detail"))
            }
        }
    }

    private func row(_ key: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(text(key))
            Text(text("\(key).detail"))
        }
    }

    private func text(_ key: String) -> String {
        l10n(key, table: "Settings")
    }
}
