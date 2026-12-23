import AppKit
import NotchCore
import SwiftUI

/// A time of day, typed or stepped, in the way of the user's clock.
struct PanelTimeField: NSViewRepresentable {
    @Binding var time: ClockTime
    let label: String
    let locale: Locale
    let layoutDirection: LayoutDirection
    let colour: Color
    let colorScheme: ColorScheme
    let submit: () -> Void
    /// False when Escape was spent on something else, and the field keeps the keyboard.
    let cancel: () -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> Picker {
        let picker = Picker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.isBordered = false
        picker.drawsBackground = false
        picker.font = .preferredFont(forTextStyle: .body)
        // A fixed day in GMT, so that no clock change can move or swallow a time. Only here: giving a
        // picker its calendar again takes the selection from the minutes back to the hour.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        picker.calendar = calendar
        picker.timeZone = .gmt
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.changed(_:))
        return picker
    }

    func updateNSView(_ picker: Picker, context: Context) {
        context.coordinator.parent = self
        picker.locale = locale
        picker.userInterfaceLayoutDirection = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        picker.appearance = NSAppearance(named: colorScheme == .light ? .aqua : .darkAqua)
        picker.textColor = NSColor(colour)
        if picker.dateValue != time.pickerDate { picker.dateValue = time.pickerDate }
        picker.setAccessibilityLabel(label)
        picker.submit = submit
        picker.cancel = cancel
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Picker, context: Context) -> CGSize? {
        nsView.fittingSize
    }

    final class Picker: NSDatePicker, PanelKeyboardInput {
        var submit: () -> Void = {}
        var cancel: () -> Bool = { true }

        override var needsPanelToBecomeKey: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func keyDown(with event: NSEvent) {
            // Return, Enter and Escape, by key code so that no layout changes them.
            switch event.keyCode {
            case 36, 76: submit()
            case 53: cancelOperation(self)
            default: super.keyDown(with: event)
            }
        }

        override func cancelOperation(_ sender: Any?) {
            guard cancel() else { return }
            (window as? NotchPanel)?.cancelEditing()
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { releaseKeyboard(of: window) }
            super.viewWillMove(toWindow: newWindow)
        }
    }

    final class Coordinator: NSObject {
        var parent: PanelTimeField

        init(_ parent: PanelTimeField) {
            self.parent = parent
        }

        @objc func changed(_ picker: NSDatePicker) {
            parent.time = ClockTime(pickerDate: picker.dateValue)
        }
    }
}
