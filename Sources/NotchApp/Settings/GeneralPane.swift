import NotchCore
import SwiftUI

struct GeneralPane: View {
    @Bindable var settings: AppSettings
    let l10n: L10n
    let login: LaunchAtLogin

    var body: some View {
        Form {
            Section {
                Picker(text("language"), selection: $settings.language) {
                    ForEach(LanguageChoice.allCases, id: \.self) { choice in
                        // Each language is named in itself.
                        Text(text("language.\(choice.rawValue)")).tag(choice)
                    }
                }
                .accessibilityLabel(text("language"))
            }
            Section {
                Toggle(text("login"), isOn: Binding(get: { login.isOn }, set: { login.setOn($0) }))
                loginNote
            }
            Section {
                Toggle(isOn: $settings.opensOnHover) {
                    Text(text("hover"))
                    Text(text("hover.detail"))
                }
                Toggle(isOn: $settings.showsOnAllDisplays) {
                    Text(text("displays"))
                    Text(text("displays.detail"))
                }
            }
        }
    }

    @ViewBuilder
    private var loginNote: some View {
        if let failure = login.failure {
            note("exclamationmark.triangle.fill", .red, l10n("login.failed", table: "Settings", failure))
        }
        switch login.status {
        case .requiresApproval:
            note("exclamationmark.circle.fill", .orange, text("login.approval"))
            Button(text("login.open")) { login.openSystemSettings() }
        case .notFound:
            note("questionmark.circle.fill", .secondary, text("login.notFound"))
        case .off, .on:
            EmptyView()
        }
    }

    private func note(_ symbol: String, _ colour: Color, _ message: String) -> some View {
        Label {
            Text(message).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(colour)
        }
        .font(.callout)
    }

    private func text(_ key: String) -> String {
        l10n(key, table: "Settings")
    }
}
