import NotchCore
import SwiftUI

/// A row with a chip for each note and what can be done with the chosen one, and under it that
/// note's page, or what stands there when there is none.
struct NotesTabView: View {
    let module: NotesModule
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var layoutDirection

    private static let rowHeight: CGFloat = 28
    private static let spacing: CGFloat = 6
    private static let edgeWidth: CGFloat = 5
    private static let dot: CGFloat = 10
    /// A longer name is cut.
    private static let longestName: CGFloat = 130

    var body: some View {
        VStack(spacing: Self.spacing) {
            row.frame(height: Self.rowHeight)
            if let trouble {
                troubleLine(trouble)
            }
            if let note = module.note {
                page(note)
            } else {
                EmptyState(symbol: "note.text", message: module.text("empty"), detail: module.text("empty.detail"))
            }
        }
        .padding(.horizontal, Theme.Metrics.contentInset)
        .frame(width: Theme.Metrics.contentSize.width, height: Theme.Metrics.contentSize.height)
    }

    // MARK: - Row

    private var row: some View {
        HStack(spacing: 8) {
            addButton
            if !module.store.canAdd {
                said(module.context.l10n("add.full", table: "Notes", NoteStore.most))
            }
            chips
            if module.wasCut {
                warning(module.text("cut"))
            }
            if module.store.canUndo {
                textButton("undo", symbol: "arrow.uturn.backward") { module.undo() }
            }
            if let note = module.note {
                actions(note)
            }
        }
    }

    private var addButton: some View {
        let label = module.store.canAdd
            ? module.text("add") : module.context.l10n("add.full", table: "Notes", NoteStore.most)
        return IconButton(symbol: "plus", label: label, kind: .prominent, size: Self.rowHeight) { module.add() }
            .disabled(!module.store.canAdd)
    }

    private var chips: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(module.store.notes) { note in
                        chip(note)
                            // A name grows as it is typed, past the end of the row.
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                                if note.id == module.chosen { scroll.scrollTo(note.id) }
                            }
                            .id(note.id)
                    }
                }
            }
            .scrollIndicators(.never)
            .fadesCutEnds()
            // The row narrows when more is said beside it. The width only, so that the user's own
            // scrolling is left alone.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                if let chosen = module.chosen { scroll.scrollTo(chosen) }
            }
            .onAppear {
                if let chosen = module.chosen { scroll.scrollTo(chosen) }
            }
            // The list too, as a note that comes back may be out of sight.
            .onChange(of: module.store.notes.map(\.id)) {
                if let chosen = module.chosen { scroll.scrollTo(chosen) }
            }
            .onChange(of: module.chosen) { _, chosen in
                if let chosen { scroll.scrollTo(chosen) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(module.text("list.label"))
    }

    /// The chosen one has a ring in its colour and heavier letters, not the colour alone.
    private func chip(_ note: Note) -> some View {
        let isChosen = note.id == module.chosen
        let name = note.title ?? module.text("chip.new")
        return Button {
            module.choose(note.id)
        } label: {
            HStack(spacing: 6) {
                colourDot(note.colour, size: Self.dot)
                Text(name)
                    .font(isChosen ? Theme.Fonts.detail.weight(.semibold) : Theme.Fonts.detail)
                    .foregroundStyle(isChosen ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
                    .writingDirection(strategy: .contentBased)
                    .frame(maxWidth: Self.longestName)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: Self.rowHeight)
            .background {
                if isChosen {
                    Capsule().fill(wash(note.colour))
                }
            }
        }
        .buttonStyle(.notch(isChosen ? .plain : .control))
        .overlay {
            if isChosen {
                Ring(width: 1.5).fill(mark(note.colour, asLine: true), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)
            } else {
                edge
            }
        }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityValue(colourName(note.colour))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder
    private func actions(_ note: Note) -> some View {
        if module.isColourRowOpen {
            colourRow(note)
        } else {
            Text(module.context.l10n("count", table: "Notes", note.text.count))
                .font(Theme.Fonts.detail.monospacedDigit())
                .foregroundStyle(theme.textSecondary)
                .fixedSize()
            copyButton(note)
        }
        IconButton(
            symbol: "paintpalette", label: module.text("colour"), kind: module.isColourRowOpen ? .selected : .plain,
            size: Self.rowHeight
        ) { module.toggleColourRow() }
        .accessibilityValue(colourName(note.colour))
        IconButton(symbol: "trash", label: module.text("delete"), size: Self.rowHeight) { module.delete() }
    }

    @ViewBuilder
    private func copyButton(_ note: Note) -> some View {
        if module.hasCopied {
            Label(module.text("copied"), systemImage: "checkmark")
                .font(Theme.Fonts.detailEmphasis)
                .foregroundStyle(theme.textPrimary)
                .fixedSize()
                .frame(height: Self.rowHeight)
        } else {
            IconButton(symbol: "square.on.square", label: module.text("copy"), size: Self.rowHeight) { module.copy() }
                .disabled(note.text.isEmpty)
        }
    }

    private func colourRow(_ note: Note) -> some View {
        HStack(spacing: 2) {
            ForEach(NoteColour.allCases, id: \.self) { colour in
                let isChosen = colour == note.colour
                Button {
                    module.setColour(colour)
                } label: {
                    colourDot(colour, size: 16)
                        // A tick as well as a ring, on the colour of the note.
                        .overlay {
                            if isChosen {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(tickColour(colour))
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(width: 26, height: Self.rowHeight)
                }
                .buttonStyle(.notch)
                .help(colourName(colour))
                .accessibilityLabel(colourName(colour))
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(module.text("colour"))
    }

    private func textButton(_ key: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).accessibilityHidden(true)
                Text(module.text(key))
            }
            .font(Theme.Fonts.detailEmphasis)
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: Self.rowHeight)
        }
        .buttonStyle(.notch(.control))
        .overlay { edge }
        .fixedSize()
    }

    /// These lie on the surface, not on a card, and on white their fill alone does not show.
    private var edge: some View {
        Ring(width: 1).fill(theme.cardStroke, style: FillStyle(eoFill: true)).allowsHitTesting(false)
    }

    // MARK: - Page

    private func page(_ note: Note) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        return NoteEditor(
            note: note.id, text: note.text, kept: module.kept, label: module.text("editor.label"),
            layoutDirection: layoutDirection, colour: theme.textPrimary, colorScheme: theme.colorScheme,
            wantsFocus: module.wantsFocus, focused: module.focused,
            changed: { module.setText($1, of: $0) }, wasCut: module.noteWasCut)
            .overlay(alignment: .topLeading) {
                if note.text.isEmpty {
                    Text(module.text("placeholder"))
                        .font(Theme.Fonts.body)
                        .foregroundStyle(theme.textSecondary)
                        // Where the editor's first letter goes.
                        .padding(.horizontal, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, Self.edgeWidth + 7)
            .padding(.trailing, 7)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .leading) {
                mark(note.colour, asLine: false).frame(width: Self.edgeWidth)
            }
            .background(wash(note.colour))
            .background(theme.card)
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme.cardStroke, lineWidth: 1).allowsHitTesting(false))
    }

    // MARK: - Notices

    private var trouble: String? {
        switch module.store.trouble {
        case .setAside: module.text("notice.setAside")
        case .unreadable: module.text("notice.unreadable")
        case .notSaved: module.text("notice.notSaved")
        case nil: nil
        }
    }

    private func troubleLine(_ words: String) -> some View {
        warning(words).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func warning(_ words: String) -> some View {
        Label {
            Text(words)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
        }
        .font(Theme.Fonts.detailEmphasis)
        .foregroundStyle(theme.textPrimary)
        .lineLimit(1)
    }

    private func said(_ words: String) -> some View {
        Text(words)
            .font(Theme.Fonts.detail)
            .foregroundStyle(theme.textSecondary)
            .fixedSize()
    }

    // MARK: - Colours

    private func mark(_ colour: NoteColour, asLine: Bool) -> Color {
        // A thin line of yellow cannot be seen on white, where the olive of the accent can.
        asLine ? theme.tint(colour.tint) : theme.noteMark(colour.tint)
    }

    private func wash(_ colour: NoteColour) -> Color {
        theme.noteMark(colour.tint).opacity(theme.noteWash)
    }

    private func tickColour(_ colour: NoteColour) -> Color {
        colour == .yellow || theme.colorScheme == .dark ? theme.onAccent : theme.surface
    }

    private func colourDot(_ colour: NoteColour, size: CGFloat) -> some View {
        Circle()
            .fill(theme.noteMark(colour.tint))
            .overlay {
                // Where the fill has no edge of its own, as yellow on white.
                if colour == .yellow, let edge = theme.accentFillStroke {
                    Circle().strokeBorder(edge, lineWidth: 1)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private func colourName(_ colour: NoteColour) -> String {
        module.text("colour.\(colour.rawValue)")
    }
}
