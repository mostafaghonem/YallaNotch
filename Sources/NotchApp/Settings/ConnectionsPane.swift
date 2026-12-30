import AppKit
import NotchCore
import SwiftUI

struct ConnectionsPane: View {
    let connection: MCPConnection
    let l10n: L10n
    var executable: URL? = Bundle.main.executableURL

    var body: some View {
        Form {
            Section {
                Toggle(text("mcp.enable"), isOn: Binding(
                    get: { connection.status == .ready }, set: connection.setEnabled))
                switch connection.status {
                case .off:
                    Text(text("mcp.off")).foregroundStyle(.secondary)
                case .ready:
                    Text(text("mcp.ready"))
                case .failed:
                    HStack {
                        Text(text("mcp.failed"))
                        Spacer()
                        Button(text("mcp.retry")) { connection.setEnabled(true) }
                    }
                }
            }
            Section {
                Text(text("mcp.access"))
                Text(text("mcp.actions"))
                Text(text("mcp.privacy"))
                Text(text("mcp.calendar"))
                Text(text("mcp.disable"))
            }
            if connection.status == .ready {
                if let executable, let setup = try? MCPSetup(executable: executable) {
                    Section {
                        Text(text("mcp.setup"))
                        copyRow("mcp.code", label: "mcp.copy.code", value: setup.claudeCode)
                        Text(text("mcp.terminal"))
                        copyRow("mcp.desktop", label: "mcp.copy.desktop", value: setup.desktopJSON)
                        Text(text("mcp.merge"))
                    }
                } else {
                    Text(text("mcp.missing"))
                }
            }
        }
    }

    private func copyRow(_ key: String, label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(text(key)).font(.headline)
                Spacer()
                Button(text("mcp.copy")) {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(value, forType: .string)
                }
                .accessibilityLabel(text(label))
            }
            Text(verbatim: value)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func text(_ key: String) -> String {
        l10n(key, table: "Settings")
    }
}
