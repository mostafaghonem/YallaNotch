#if DEBUG
import AppKit
import NotchCore
import SwiftUI
import UniformTypeIdentifiers

extension TrayModule {
    /// The module holding files that are only names: no folder, and nothing is sent.
    static func fixture(context: ModuleContext, names: [String]) -> TrayModule {
        let module = TrayModule(context: context, folder: nil, sharing: NoAirDrop())
        module.preview(items: names.enumerated().map { index, name in
            TrayItem(
                id: UUID(), bookmark: Data(), name: name, path: "/fixture/\(index)/\(name)",
                addedAt: SnapshotScene.date, isOwnedCopy: false)
        })
        return module
    }
}

extension TrayModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        /// The system's picture for a kind of file, which stands for a thumbnail.
        func picture(_ name: String) -> NSImage {
            let type = UTType(filenameExtension: (name as NSString).pathExtension) ?? .folder
            let image = NSWorkspace.shared.icon(for: type)
            image.size = NSSize(width: TrayTabView.thumbnailSide, height: TrayTabView.thumbnailSide)
            return image
        }
        func items(_ names: [String]) -> [TrayItem] {
            names.enumerated().map { index, name in
                TrayItem(
                    id: UUID(), bookmark: Data(), name: name, path: "/fixture/\(index)/\(name)",
                    addedAt: SnapshotScene.date, isOwnedCopy: false)
            }
        }
        func tray(
            _ names: [String], missing: [Int] = [], cleared: Bool = false, dragZone: TrayDropZone? = nil,
            notice: TrayNotice? = nil, airDrop: Bool = true, hovered: Int? = nil, removed: Int? = nil,
            focused: Int? = nil
        ) -> AnyView {
            let module = TrayModule(context: context, folder: nil, sharing: NoAirDrop())
            let items = items(names)
            module.preview(
                items: items, missing: Set(missing.map { items[$0].id }), cleared: cleared,
                thumbnails: Dictionary(uniqueKeysWithValues: items.map { ($0.path, picture($0.name)) }),
                dragZone: dragZone, notice: notice, airDrop: airDrop, hovered: hovered.map { items[$0].id },
                removed: removed.map { items[$0].id }, focused: focused.map { items[$0].id })
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .tray)
        }
        let report = SnapshotScene.text("Report.pdf", "تقرير.pdf", context)
        let some = [report, SnapshotScene.text("Beach.jpg", "الشاطئ.jpg", context), "Notes.txt", "Archive.zip"]
        let long = [
            "Quarterly financial report, final revision 3.pdf",
            "التقرير المالي للربع الرابع النسخة النهائية المعتمدة.pdf",
            "Screenshot 2026-12-22 at 10.42.07.png",
            "صورة العائلة في رحلة الصيف على الشاطئ.jpg",
            "presentation_v12_really_final_FINAL.key",
            "ملخص Meeting notes اجتماع الفريق.docx",
        ]
        let many = (1...50).map { "\(SnapshotScene.text("Invoice", "فاتورة", context)) \($0).pdf" }

        func sent(_ count: Int, geometry: NotchGeometry = SnapshotScene.notched) -> AnyView {
            let module = TrayModule(context: context, folder: nil, sharing: NoAirDrop())
            return SnapshotScene.closed(
                context: context, alert: module.sentAlert(files: count, now: SnapshotScene.date), geometry: geometry)
        }

        return [
            ("tray-airdrop-sent-1", sent(1)),
            ("tray-airdrop-sent-2", sent(2)),
            ("tray-airdrop-sent-3", sent(3)),
            ("tray-airdrop-sent-11", sent(11)),
            ("tray-airdrop-sent-no-notch", sent(50, geometry: SnapshotScene.plain)),
            ("tray-empty", tray([])),
            ("tray-items", tray(some)),
            ("tray-long-names", tray(long)),
            ("tray-focus", tray(some, focused: 1)),
            ("tray-focus-missing", tray(some, missing: [1], focused: 1)),
            ("tray-missing", tray(some, missing: [0, 2])),
            ("tray-hover", tray(some, hovered: 1)),
            ("tray-hover-missing", tray(some, missing: [1], hovered: 1)),
            ("tray-full", tray(many, notice: .full)),
            ("tray-drag-empty", tray([], dragZone: .tray)),
            ("tray-drag", tray(some, dragZone: .tray)),
            ("tray-drag-full", tray(many, dragZone: .full)),
            ("tray-removed", tray(some, removed: 1)),
            ("tray-drag-airdrop", tray(some, dragZone: .airDrop)),
            ("tray-cleared", tray(some, cleared: true)),
            ("tray-receive-failed", tray(some, notice: .receiveFailed)),
            ("tray-airdrop-failed", tray(some, notice: .airDropFailed)),
            ("tray-airdrop-unavailable", tray(some, airDrop: false)),
            ("tray-empty-airdrop-unavailable", tray([], airDrop: false)),
        ]
    }
}

/// Sends nothing, ever.
private final class NoAirDrop: AirDropSharing {
    func canShare(_ urls: [URL]) -> Bool { false }
    func share(_ urls: [URL], completion: @escaping (Error?) -> Void) {}
}
#endif
