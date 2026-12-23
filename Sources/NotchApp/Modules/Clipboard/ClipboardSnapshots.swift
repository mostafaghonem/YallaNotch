#if DEBUG
import NotchCore
import SwiftUI

/// Made-up copies only. No clipboard is ever opened: asking for one stops the run.
extension ClipboardModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        func entry(_ string: String, minutes: Double) -> ClipboardEntry? {
            ClipboardEntry(
                content: ClipboardItem(entries: [.init(type: "public.utf8-plain-text", data: Data(string.utf8))]),
                copiedAt: SnapshotScene.date - minutes * 60)
        }
        func picture(_ tag: UInt8, minutes: Double) -> ClipboardEntry? {
            ClipboardEntry(
                content: ClipboardItem(entries: [.init(type: "public.png", data: Data([tag]))]),
                copiedAt: SnapshotScene.date - minutes * 60)
        }
        /// Flat shapes, which stand for a photograph or a screenshot.
        func drawing(width: Int, height: Int) -> CGImage? {
            let drawing = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            drawing?.setFillColor(red: 0.55, green: 0.71, blue: 0.82, alpha: 1)
            drawing?.fill(CGRect(x: 0, y: 0, width: width, height: height))
            drawing?.setFillColor(red: 0.30, green: 0.50, blue: 0.36, alpha: 1)
            drawing?.fill(CGRect(x: 0, y: 0, width: width, height: height / 3))
            drawing?.setFillColor(red: 0.97, green: 0.86, blue: 0.55, alpha: 1)
            drawing?.fillEllipse(in: CGRect(x: width / 6, y: height / 2, width: height / 4, height: height / 4))
            return drawing?.makeImage()
        }

        let mixed = [
            entry(text("Meet at the north gate at seven, and bring the tickets with you.",
                       "نلتقي عند البوابة الشمالية في السابعة، وأحضر التذاكر معك."), minutes: 0.3),
            entry("https://www.example.com/articles/2026/quiet-software?ref=home", minutes: 2),
            picture(1, minutes: 5),
            entry(text("Invoice 2026-114\nTotal: 3,450.00\nDue: 5 January", "فاتورة 2026-114\nالإجمالي: 3450.00\nالاستحقاق: 5 يناير"), minutes: 12),
            entry("swift test -Xswiftc -warnings-as-errors", minutes: 25),
            picture(2, minutes: 47),
            entry("https://docs.example.org", minutes: 70),
            entry(text("Thank you", "شكرًا جزيلًا"), minutes: 130),
            entry("#FFFF39", minutes: 200),
            entry("support@example.com", minutes: 300),
            entry(text("A much longer note that goes on well past the four lines a card can show, so that it has to be cut off somewhere near the end of the fourth line.",
                       "ملاحظة أطول بكثير تستمر إلى ما بعد الأسطر الأربعة التي تتسع لها البطاقة، ولذلك لا بد من قطعها قرب نهاية السطر الرابع."), minutes: 1500),
            entry(text("Milk, eggs, bread", "حليب، بيض، خبز"), minutes: 3000),
        ].compactMap { $0 }
        let long = [
            entry("Donaudampfschifffahrtsgesellschaftskapitänsmützenhalterungsschraube", minutes: 1),
            entry("https://averyveryveryveryverylongsubdomain.of.another.long.example.com/and/a/path/that/never/ends/at/all?query=abcdefghijklmnopqrstuvwxyz0123456789", minutes: 2),
            entry("اجتماع الفريق Sprint review يوم الأحد الساعة 10:30 في غرفة Cairo", minutes: 3),
            entry("Send the file تقرير_الربع.pdf to Sara before Thursday, please", minutes: 4),
            entry("ｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗｗ👨‍👩‍👧‍👦👨‍👩‍👧‍👦👨‍👩‍👧‍👦", minutes: 5),
        ].compactMap { $0 }

        func history(_ entries: [ClipboardEntry], pinned: [Int] = []) -> ClipboardHistory {
            var history = ClipboardHistory()
            entries.reversed().forEach { history.add($0) }
            pinned.forEach { history.setPinned(entries[$0].id, true) }
            return history
        }
        var thumbnails: [UUID: CGImage] = [:]
        thumbnails[mixed[2].id] = drawing(width: 304, height: 171)
        thumbnails[mixed[5].id] = drawing(width: 150, height: 304)

        func scene(
            _ entries: [ClipboardEntry] = mixed, pinned: [Int] = [], isOn: Bool = true, isRefused: Bool = false,
            canUndo: Bool = false, search: String = "", hovered: Int? = nil, focused: Int? = nil, copied: Int? = nil,
            notice: ClipboardNotice? = nil, asking: Bool = false
        ) -> AnyView {
            let shared = SharedClipboard(settings: context.settings) {
                preconditionFailure("A snapshot opened a clipboard.")
            }
            let module = ClipboardModule(context: context, clipboard: shared)
            module.preview(
                Preview(
                    isOn: isOn, isRefused: isRefused, history: history(entries, pinned: pinned), canUndo: canUndo,
                    date: SnapshotScene.date),
                search: search, hovered: hovered.map { entries[$0].id }, focused: focused.map { entries[$0].id },
                copied: copied.map { entries[$0].id }, notice: notice, asking: asking, thumbnails: thumbnails)
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .clipboard)
        }

        let scenes: [(name: String, view: AnyView)] = [
            ("clipboard-off", scene([], isOn: false)),
            ("clipboard-refused", scene([], isRefused: true)),
            ("clipboard-empty", scene([])),
            ("clipboard-cleared", scene([], canUndo: true)),
            ("clipboard-cleared-pinned", scene(Array(mixed.prefix(2)), pinned: [0, 1], canUndo: true)),
            ("clipboard-items", scene()),
            ("clipboard-pinned", scene(pinned: [1, 2])),
            ("clipboard-hover", scene(pinned: [0], hovered: 1)),
            ("clipboard-hover-pinned", scene(pinned: [0], hovered: 0)),
            ("clipboard-focus", scene(focused: 2)),
            ("clipboard-copied", scene(copied: 0)),
            ("clipboard-search", scene(search: text("the", "في"))),
            ("clipboard-search-none", scene(search: "zebra")),
            ("clipboard-long", scene(long)),
            ("clipboard-pin-limit", scene(pinned: [0, 1, 3, 4, 6], notice: .pinLimit)),
            ("clipboard-copy-failed", scene(notice: .copyFailed)),
            ("clipboard-ask", scene(pinned: [0], asking: true)),
        ]
        let contrasted = ["clipboard-off", "clipboard-hover", "clipboard-focus", "clipboard-copied"]
        return scenes + scenes.filter { contrasted.contains($0.name) }.map {
            ("contrast-\($0.name)", AnyView($0.view.environment(
                \.forcedAccessibility, ForcedAccessibility(increasedContrast: true))))
        }
    }
}
#endif
