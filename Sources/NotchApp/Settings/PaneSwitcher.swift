import AppKit
import SwiftUI

/// The system's segmented control. SwiftUI's segmented picker does not turn it round for Arabic
/// when only the app's language is Arabic, so its direction is set here.
struct PaneSwitcher: NSViewRepresentable {
    @Binding var pane: SettingsPane
    let titles: [String]
    let label: String
    let direction: LayoutDirection

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSSegmentedControl {
        NSSegmentedControl(
            labels: titles, trackingMode: .selectOne,
            target: context.coordinator, action: #selector(Coordinator.changed))
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.select = { pane = SettingsPane.allCases[$0] }
        for (index, title) in titles.enumerated() {
            control.setLabel(title, forSegment: index)
        }
        control.userInterfaceLayoutDirection = direction == .rightToLeft ? .rightToLeft : .leftToRight
        control.selectedSegment = SettingsPane.allCases.firstIndex(of: pane) ?? 0
        // On the cell, which is what VoiceOver reads as the group.
        control.cell?.setAccessibilityLabel(label)
    }

    final class Coordinator: NSObject {
        var select: (Int) -> Void = { _ in }

        @objc func changed(_ control: NSSegmentedControl) {
            select(control.selectedSegment)
        }
    }
}
