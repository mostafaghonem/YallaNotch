import AppKit
import NotchCore
import SwiftUI

/// The page of a note: plain text in an `NSTextView`. It takes the keyboard when it is clicked, or
/// once when it is asked to, and never by itself. Each note that has shown has a view of its own in
/// the one scroll view, so that undo belongs to that note: a text view whose text is swapped moves
/// the ranges of what it could undo.
struct NoteEditor: NSViewRepresentable {
    let note: Note.ID
    let text: String
    /// The notes whose views are worth keeping: a view holds its note's undo.
    let kept: Set<Note.ID>
    /// What VoiceOver calls it.
    let label: String
    /// The direction of an empty note.
    let layoutDirection: LayoutDirection
    let colour: Color
    let colorScheme: ColorScheme
    /// Take the keyboard, then say so with `focused`.
    let wantsFocus: Bool
    let focused: () -> Void
    /// What is now written in a note, which is not always the note that shows.
    let changed: (Note.ID, String) -> Void
    /// Text was refused, as the note is as long as it can be.
    let wasCut: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> ScrollView {
        let scrollView = ScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        return scrollView
    }

    func updateNSView(_ scrollView: ScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        scrollView.appearance = NSAppearance(named: colorScheme == .light ? .aqua : .darkAqua)
        coordinator.show(note, text: text, in: scrollView)
        coordinator.drop(allBut: kept)
        coordinator.textView?.setAccessibilityLabel(label)
        if wantsFocus { coordinator.takeKeyboard() }
    }

    final class ScrollView: NSScrollView {
        /// An editor that goes must not leave the panel holding the keyboard. Later, because this
        /// is called in the middle of a view update.
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil { releaseKeyboard(of: window) }
            super.viewWillMove(toWindow: newWindow)
        }
    }

    final class TextView: NSTextView {
        /// What can be undone in this note.
        let history = UndoManager()

        convenience init() {
            self.init(frame: .zero)
            isRichText = false
            importsGraphics = false
            allowsUndo = true
            drawsBackground = false
            font = .preferredFont(forTextStyle: .body)
            // Underlines only, in the languages the system checks. Nothing is corrected.
            isContinuousSpellCheckingEnabled = true
            isAutomaticQuoteSubstitutionEnabled = false
            isAutomaticDashSubstitutionEnabled = false
            isAutomaticTextReplacementEnabled = false
            isAutomaticSpellingCorrectionEnabled = false
            isAutomaticLinkDetectionEnabled = false
            isAutomaticDataDetectionEnabled = false
            smartInsertDeleteEnabled = false
            inlinePredictionType = .no
            // Its popover would be a window of its own, outside the panel.
            writingToolsBehavior = .none
            maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            isVerticallyResizable = true
            isHorizontallyResizable = false
            autoresizingMask = .width
            textContainer?.widthTracksTextView = true
        }

        override var needsPanelToBecomeKey: Bool { true }
        /// The panel is usually not key, and the first click must still put the caret here.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        /// Text only, pasted or dropped: a file must not leave its path behind.
        override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
        override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [.string] }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteEditor
        /// The view of the note that shows.
        private(set) weak var textView: TextView?
        /// The note that shows. What is typed goes to it, whatever the module has chosen since.
        private var loaded: Note.ID?
        private var views: [Note.ID: TextView] = [:]
        private var isLoading = false
        private var isTakingKeyboard = false

        init(_ parent: NoteEditor) {
            self.parent = parent
        }

        /// Puts the note on screen. While the input method is composing, the same note is left
        /// alone; another note ends the composition.
        func show(_ note: Note.ID, text: String, in scrollView: NSScrollView) {
            if loaded == note, let textView {
                if !textView.hasMarkedText() && !isSame(textView, text) {
                    replaceText(with: text, in: textView)
                } else {
                    style(textView)
                }
                return
            }
            var wasEditing = false
            if let loaded, let old = textView {
                wasEditing = old.window?.firstResponder === old
                if old.hasMarkedText() {
                    isLoading = true
                    old.unmarkText()
                    old.inputContext?.discardMarkedText()
                    isLoading = false
                    send(old.string, of: loaded)
                }
                old.breakUndoCoalescing()
            }
            let new = views[note] ?? makeTextView(of: note)
            loaded = note
            textView = new
            new.frame = NSRect(origin: .zero, size: scrollView.contentSize)
            scrollView.documentView = new
            if !isSame(new, text) {
                replaceText(with: text, in: new)
            } else {
                style(new)
            }
            new.scrollToBeginningOfDocument(nil)
            // Typing goes on, in the note now on screen.
            if wasEditing { takeKeyboard() }
        }

        /// What could be undone in a note that is gone for good goes with its view.
        func drop(allBut kept: Set<Note.ID>) {
            for (note, view) in views where !kept.contains(note) && view !== textView {
                NotificationCenter.default.removeObserver(self, name: nil, object: view.history)
                views[note] = nil
            }
        }

        private func isSame(_ textView: TextView, _ text: String) -> Bool {
            textView.textStorage?.mutableString.isEqual(to: text) == true
        }

        private func makeTextView(of note: Note.ID) -> TextView {
            let textView = TextView()
            textView.delegate = self
            // Undo and redo change the text without saying so to the delegate.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(takeText), name: name, object: textView.history)
            }
            views[note] = textView
            return textView
        }

        /// Not an edit: nothing to tell, and what could be undone no longer fits.
        private func replaceText(with text: String, in textView: TextView) {
            isLoading = true
            textView.string = text
            textView.history.removeAllActions()
            textView.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
            isLoading = false
            style(textView)
        }

        /// Each paragraph runs the way its own text does, and one without letters the way of the app.
        func style(_ textView: TextView) {
            guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }
            let app: NSWritingDirection = parent.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
            let string = storage.string as NSString
            let colour = NSColor(parent.colour)
            var base: [NSAttributedString.Key: Any] = [
                .font: NSFont.preferredFont(forTextStyle: .body),
                .foregroundColor: colour,
            ]
            func paragraphStyle(_ text: String) -> NSParagraphStyle {
                let direction: NSWritingDirection = switch TextDirection.of(text) {
                case .leftToRight: .leftToRight
                case .rightToLeft: .rightToLeft
                case nil: app
                }
                let style = NSMutableParagraphStyle()
                style.baseWritingDirection = direction
                style.alignment = direction == .rightToLeft ? .right : .left
                return style
            }
            storage.beginEditing()
            var location = 0
            var last = ""
            while location < string.length {
                let range = string.paragraphRange(for: NSRange(location: location, length: 0))
                last = string.substring(with: range)
                // Only where it differs: setting attributes lays the text out again.
                let wanted = paragraphStyle(last)
                if !has(wanted, colour: colour, in: range, of: storage) {
                    var attributes = base
                    attributes[.paragraphStyle] = wanted
                    storage.setAttributes(attributes, range: range)
                }
                location = NSMaxRange(range)
            }
            storage.endEditing()
            // What is typed next, which is also where the caret waits in an empty line at the end.
            let caret = textView.selectedRange().location
            let line: String
            if caret >= string.length && (string.length == 0 || last.last?.isNewline == true) {
                line = ""
            } else {
                line = string.substring(with: string.paragraphRange(
                    for: NSRange(location: min(caret, string.length), length: 0)))
            }
            base[.paragraphStyle] = paragraphStyle(line)
            textView.typingAttributes = base
            textView.insertionPointColor = colour
        }

        private func has(
            _ style: NSParagraphStyle, colour: NSColor, in range: NSRange, of storage: NSTextStorage
        ) -> Bool {
            var covered = NSRange()
            let set = storage.attribute(
                .paragraphStyle, at: range.location, longestEffectiveRange: &covered, in: range) as? NSParagraphStyle
            guard set?.baseWritingDirection == style.baseWritingDirection, set?.alignment == style.alignment,
                NSMaxRange(covered) >= NSMaxRange(range)
            else { return false }
            let coloured = storage.attribute(
                .foregroundColor, at: range.location, longestEffectiveRange: &covered, in: range) as? NSColor
            return coloured == colour && NSMaxRange(covered) >= NSMaxRange(range)
        }

        func takeKeyboard() {
            guard !isTakingKeyboard else { return }
            isTakingKeyboard = true
            // After this update, which may be part of putting the view in its window.
            Task {
                isTakingKeyboard = false
                guard let textView, let panel = textView.window as? NotchPanel, panel.allowsKey else { return }
                panel.makeKey()
                _ = panel.makeFirstResponder(textView)
                parent.focused()
            }
        }

        /// A Swift string of its own: the view's is bridged, and slow to walk through.
        private func native(_ text: String) -> String {
            var copy = text
            copy.makeContiguousUTF8()
            return copy
        }

        /// Later, as the module must not be changed in the middle of a view update.
        private func send(_ text: String, of note: Note.ID) {
            let changed = parent.changed
            let written = native(text)
            Task { changed(note, written) }
        }

        // MARK: - NSTextViewDelegate

        func undoManager(for view: NSTextView) -> UndoManager? {
            (view as? TextView)?.history
        }

        func textDidChange(_ notification: Notification) {
            takeText()
        }

        /// What is in the view is what the note says.
        @objc private func takeText() {
            guard !isLoading, let textView, let loaded else { return }
            trim(textView)
            style(textView)
            parent.changed(loaded, native(textView.string))
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isLoading, let textView, !textView.hasMarkedText(), textView.string.isEmpty else { return }
            style(textView)
        }

        /// What the input method composed is let in whole, and cut once it is done.
        private func trim(_ textView: TextView) {
            // No text has more characters than UTF-16 units, which are counted at once.
            guard !textView.hasMarkedText(), (textView.textStorage?.length ?? 0) > Note.longestText else { return }
            let excess = native(textView.string).count - Note.longestText
            guard excess > 0 else { return }
            let text = textView.string
            let caret = Range(textView.selectedRange(), in: text)?.lowerBound ?? text.endIndex
            let start = text.index(caret, offsetBy: -excess, limitedBy: text.startIndex) ?? text.startIndex
            let range = NSRange(start..<caret, in: text)
            isLoading = true
            textView.textStorage?.replaceCharacters(in: range, with: "")
            isLoading = false
            textView.history.removeAllActions()
            parent.wasCut()
        }

        func textView(
            _ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?
        ) -> Bool {
            // Nil: only the attributes change.
            guard let replacementString, !textView.hasMarkedText(),
                textView.undoManager?.isUndoing != true, textView.undoManager?.isRedoing != true,
                let part = NoteLimit.cut(replacementString, replacing: range, in: textView.string)
            else { return true }
            parent.wasCut()
            if !part.isEmpty { textView.insertText(part, replacementRange: range) }
            return false
        }

        func textView(_ textView: NSTextView, doCommandBy command: Selector) -> Bool {
            // While composing, the keys belong to the input method.
            guard !textView.hasMarkedText() else { return false }
            switch command {
            case #selector(NSResponder.insertNewline(_:)):
                guard let edit = ListReturn.edit(in: textView.string, selection: textView.selectedRange())
                else { return false }
                textView.breakUndoCoalescing()
                textView.insertText(edit.text, replacementRange: edit.range)
                textView.breakUndoCoalescing()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                // Escape ends the editing. What is written stays.
                (textView.window as? NotchPanel)?.cancelEditing()
                return true
            default:
                return false
            }
        }
    }
}
