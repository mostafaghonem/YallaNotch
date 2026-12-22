import AppKit
import SwiftUI

struct AboutPane: View {
    let l10n: L10n

    var body: some View {
        Form {
            Section {
                VStack(spacing: 2) {
                    Text(info("CFBundleName")).font(.title2.weight(.semibold))
                    Text(l10n("about.version", table: "Settings", info("CFBundleShortVersionString")))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
            Section {
                LicenceText(
                    text: licence ?? l10n("about.licence.missing", table: "Settings"),
                    label: l10n("about.licence", table: "Settings"))
                    .frame(height: 220)
            } header: {
                Text(l10n("about.licence", table: "Settings"))
            }
        }
    }

    private func info(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    private var licence: String? {
        Bundle.main.url(forResource: "mediaremote-adapter-LICENSE", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}

/// A read-only text view: it takes keyboard focus, scrolls with the arrows and lets the text be
/// selected. The licence is English, so it reads left to right in either language.
private struct LicenceText: NSViewRepresentable {
    let text: String
    let label: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        // Always in sight: the text ends at a paragraph, and would look complete.
        scroll.scrollerStyle = .legacy
        scroll.autohidesScrollers = false
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.drawsBackground = false
            view.font = .preferredFont(forTextStyle: .subheadline)
            view.textColor = .labelColor
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        view.setAccessibilityLabel(label)
        guard view.string != text else { return }
        view.string = text
        view.baseWritingDirection = .leftToRight
        view.alignment = .left
    }
}
