#if DEBUG
import NotchCore
import SwiftUI

/// Made-up notes without a file. No clipboard is ever opened: asking for one stops the run.
extension NotesModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func say(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        func module(file: URL? = nil) -> NotesModule {
            NotesModule(
                context: context, file: file, defaults: ForgetfulDefaults(), clock: { SnapshotScene.date },
                clipboard: { preconditionFailure("A snapshot opened a clipboard.") })
        }
        /// A module with a note for each text, in the colours the store gives in turn, and the
        /// one at `chosen` shown.
        func notes(_ texts: [String], chosen: Int = 0) -> NotesModule {
            let module = module()
            for text in texts {
                module.add()
                if let id = module.chosen { module.setText(text, of: id) }
            }
            module.save()
            if module.store.notes.indices.contains(chosen) { module.choose(module.store.notes[chosen].id) }
            return module
        }
        /// A module whose file in a temporary folder is damaged.
        func troubled() -> NotesModule {
            let folder = FileManager.default.temporaryDirectory.appending(path: "notes-snapshot-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }
            let file = folder.appending(path: "notes.json")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? Data("damaged".utf8).write(to: file)
            let module = module(file: file)
            module.start()
            return module
        }
        func tab(_ notes: NotesModule) -> AnyView {
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, notes], tab: .notes)
        }

        let week = say(
            "Ideas for the week\n• A short video before and after\n• Customer number: 0100 123 4567\n• Buy a new charger",
            "أفكار الأسبوع\n• فيديو قصير قبل وبعد\n• رقم العميل: 4567 123 0100\n• شراء شاحن جديد")
        let six = [
            week,
            say("Groceries\n- Milk\n- Eggs\n- Bread", "المشتريات\n- حليب\n- بيض\n- خبز"),
            say("Call Sara about the lease", "الاتصال بسارة بشأن العقد"),
            say("Gift ideas\nA plant, a notebook", "أفكار هدايا\nنبتة أو دفتر"),
            say("Books to read", "كتب للقراءة"),
            say("Wi-Fi at the cabin", "شبكة البيت الريفي"),
        ]
        let long = say("Meeting notes", "محضر الاجتماع") + "\n"
            + (1...30).map {
                say(
                    "\($0). A point that was discussed at some length, with what was decided about it and who will follow it up before the next meeting.",
                    "\($0). نقطة نوقشت بالتفصيل، مع ما تقرر بشأنها ومن سيتابعها قبل الاجتماع القادم.")
            }.joined(separator: "\n")
        let mixed = "مراجعة الملف مع فريق التصميم\nSend the final PDF to Sara\n- النسخة العربية v3\n• English copy, page 2\n10:30 - 11:00"
        let names = (1...30).map { say("Note \($0)", "ملاحظة \($0)") }

        func coloured(_ colour: NoteColour) -> NotesModule {
            let module = notes(six)
            module.setColour(colour)
            return module
        }
        func deleted() -> NotesModule {
            let module = notes(six, chosen: 2)
            module.delete()
            return module
        }
        func onlyDeleted() -> NotesModule {
            let module = notes([week])
            module.delete()
            return module
        }
        func state(_ module: NotesModule, colourRow: Bool = false, cut: Bool = false, copied: Bool = false) -> AnyView {
            module.preview(colourRow: colourRow, cut: cut, copied: copied)
            return tab(module)
        }

        var scenes: [(name: String, view: AnyView)] = [
            ("notes-none", tab(module())),
            ("notes-new", tab(notes([""]))),
            ("notes-one", tab(notes([week]))),
            ("notes-six", tab(notes(six))),
        ]
        scenes += NoteColour.allCases.map { ("notes-page-\($0.rawValue)", tab(coloured($0))) }
        scenes += [
            ("notes-last-chosen", tab(notes(six, chosen: 5))),
            ("notes-long", tab(notes([long]))),
            ("notes-mixed", tab(notes([mixed]))),
            ("notes-list", tab(notes([six[1]]))),
            ("notes-colour-row", state(notes(six, chosen: 1), colourRow: true)),
            ("notes-copied", state(notes(six), copied: true)),
            ("notes-undo", tab(deleted())),
            ("notes-undo-none-left", tab(onlyDeleted())),
            ("notes-full", tab(notes(names, chosen: 29))),
            ("notes-full-note", state(
                notes([String(repeating: say("word ", "كلمة "), count: Note.longestText / 5)] + six.dropFirst()),
                cut: true)),
            ("notes-trouble", tab(troubled())),
        ]
        // The fullest row there can be: everything that can be said at once.
        let crowded = notes(names)
        crowded.delete()
        crowded.add()
        if let id = crowded.chosen { crowded.setText(long, of: id) }
        scenes.append(("notes-crowded", state(crowded, cut: true)))

        let contrasted = ["notes-none", "notes-six", "notes-colour-row", "notes-undo", "notes-mixed"]
        return scenes + scenes.filter { contrasted.contains($0.name) }.map {
            ("contrast-\($0.name)", AnyView($0.view.environment(
                \.forcedAccessibility, ForcedAccessibility(increasedContrast: true))))
        }
    }
}
#endif
