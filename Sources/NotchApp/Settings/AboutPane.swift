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
            if licences.isEmpty {
                Section {
                    Text(l10n("about.licence.missing", table: "Settings"))
                }
            }
            ForEach(licences) { licence in
                let title = l10n("about.licence", table: "Settings", licence.library)
                Section {
                    LicenceText(text: licence.text, label: title)
                        .frame(height: 120)
                } header: {
                    Text(title)
                }
            }
        }
    }

    private func info(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    /// Every `<library>-LICENSE.txt` the bundle ships, by library name.
    private var licences: [Licence] {
        let suffix = "-LICENSE"
        return (Bundle.main.urls(forResourcesWithExtension: "txt", subdirectory: nil) ?? [])
            .compactMap { url in
                let name = url.deletingPathExtension().lastPathComponent
                guard name.hasSuffix(suffix), let text = try? String(contentsOf: url, encoding: .utf8)
                else { return nil }
                return Licence(library: String(name.dropLast(suffix.count)), text: text)
            }
            .sorted { $0.library.localizedStandardCompare($1.library) == .orderedAscending }
    }

    private struct Licence: Identifiable {
        let library: String
        let text: String
        var id: String { library }
    }
}

/// A read-only text view: it takes keyboard focus, scrolls with the arrows and lets the text be
/// selected. A licence is English, so it reads left to right in either language.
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
