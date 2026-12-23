import AppKit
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
                    if kind == .linkCleaned { linkNotes }
                }
            } header: {
                Text(text("activities.alerts"))
            }
            Section {
                ForEach(ModuleID.hideableTabs.filter(ModuleRegistry.installed.contains), id: \.self) { tab in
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

    /// Cleaning links changes the clipboard, so the switch says what is read and what macOS asks,
    /// and when macOS refuses.
    @ViewBuilder
    private var linkNotes: some View {
        VStack(alignment: .leading, spacing: 6) {
            note("links.privacy")
            note("links.permission")
        }
        if settings.isOn(.linkCleaned), settings.clipboardAccessRefused {
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(text("links.refused")).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Button(text("links.openSettings")) { openClipboardSettings() }
            }
            .font(.callout)
        }
    }

    private func note(_ key: String) -> some View {
        Text(text(key))
            // The size of the switches' own details above.
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openClipboardSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")
        else { return }
        NSWorkspace.shared.open(url)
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
