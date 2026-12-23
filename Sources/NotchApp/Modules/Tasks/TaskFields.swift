import AppKit
import NotchCore
import SwiftUI

/// The text field of the panel. It takes the keyboard when it is clicked, and never by itself.
/// Return and Escape come to it after the input method has had them.
struct PanelTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    /// The direction of the app, for as long as the text has none of its own.
    let layoutDirection: LayoutDirection
    let colour: Color
    let placeholderColour: Color
    /// Grows each time the field is asked for, by a click on something that means "edit".
    var focusRequest = 0
    let submit: () -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .preferredFont(forTextStyle: .body)
        field.usesSingleLineMode = true
        // A long title shows its beginning while it is not being edited, and scrolls while it is.
        field.cell?.lineBreakMode = .byTruncatingTail
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        context.coordinator.focusRequest = focusRequest
        context.coordinator.field = field
        // Undo and redo change the text without saying so to the field.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(
                context.coordinator, selector: #selector(Coordinator.takeText), name: name, object: nil)
        }
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        field.setAccessibilityLabel(placeholder)
        if let editor = field.currentEditor() as? NSTextView {
            // Setting any property of a field that is being edited ends the edit, so only the
            // editor is touched. Writing over text the input method is composing would break it.
            if !editor.hasMarkedText() && editor.string != text {
                editor.string = text
                // Command-Z must not bring back a title that has been saved.
                editor.undoManager?.removeAllActions()
            }
        } else {
            field.stringValue = text
            field.textColor = NSColor(colour)
            field.placeholderAttributedString = placeholderString
        }
        coordinator.follow(field)
        if focusRequest != coordinator.focusRequest {
            coordinator.focusRequest = focusRequest
            // After this update, which may be part of putting the field in its window.
            Task {
                guard let panel = field.window as? NotchPanel, panel.allowsKey else { return }
                panel.makeKey()
                _ = panel.makeFirstResponder(field)
            }
        }
    }

    private var placeholderString: NSAttributedString {
        let isRightToLeft = layoutDirection == .rightToLeft
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = isRightToLeft ? .rightToLeft : .leftToRight
        style.alignment = isRightToLeft ? .right : .left
        style.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: placeholder, attributes: [
            .font: NSFont.preferredFont(forTextStyle: .body), .foregroundColor: NSColor(placeholderColour),
            .paragraphStyle: style,
        ])
    }

    final class Field: NSTextField {
        override var needsPanelToBecomeKey: Bool { true }
        /// The panel is usually not key, and the first click must still put the caret here.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { releaseKeyboard(of: window) }
            super.viewWillMove(toWindow: newWindow)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PanelTextField
        var focusRequest = 0
        weak var field: NSTextField?

        init(_ parent: PanelTextField) {
            self.parent = parent
        }

        /// The field runs the way its text does.
        func follow(_ field: NSTextField) {
            let editor = field.currentEditor() as? NSTextView
            guard editor?.hasMarkedText() != true else { return }
            let direction: NSWritingDirection = switch TextDirection.of(editor?.string ?? field.stringValue) {
            case .leftToRight: .leftToRight
            case .rightToLeft: .rightToLeft
            case nil: parent.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
            }
            let alignment: NSTextAlignment = direction == .rightToLeft ? .right : .left
            if let editor {
                editor.baseWritingDirection = direction
                editor.alignment = alignment
            } else {
                field.baseWritingDirection = direction
                field.alignment = alignment
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            takeText()
        }

        /// What is in the field is what is being typed.
        @objc func takeText() {
            guard let field, let editor = field.currentEditor() as? NSTextView else { return }
            parent.text = editor.string
            follow(field)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            // While composing, both keys belong to the input method.
            guard !textView.hasMarkedText() else { return false }
            switch command {
            case #selector(NSResponder.insertNewline(_:)):
                parent.submit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.cancel()
                (control.window as? NotchPanel)?.cancelEditing()
                return true
            default:
                return false
            }
        }
    }
}

/// A time of day, typed or stepped, in the way of the user's clock.
struct PanelTimeField: NSViewRepresentable {
    @Binding var time: ClockTime
    let label: String
    let locale: Locale
    let layoutDirection: LayoutDirection
    let colour: Color
    let colorScheme: ColorScheme
    let submit: () -> Void
    let cancel: () -> Void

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
        var cancel: () -> Void = {}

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
            cancel()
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

/// A field that goes, as when its tab does, must not leave the panel holding the keyboard. Later,
/// because this is called in the middle of a view update.
private func releaseKeyboard(of window: NSWindow?) {
    guard let panel = window as? NotchPanel else { return }
    Task { panel.releaseKeyboard() }
}
