import AppKit
import NotchCore
import SwiftUI
import UniformTypeIdentifiers

/// Under the whole open surface: it takes the drags, and marks the surface while one is over it.
struct TrayDropSurface: View {
    let module: TrayModule
    @Environment(\.theme) private var theme

    var body: some View {
        // Inside the surface's own corners and flared sides, so that the whole outline shows.
        let inset: CGFloat = 4
        let shape = RoundedRectangle(cornerRadius: theme.surfaceRadius - inset, style: .continuous)
        ZStack {
            TrayDropArea(module: module)
            if module.dragZone != nil {
                // Full is also dashed: yellow and orange are close.
                let isFull = module.dragZone == .full
                shape.strokeBorder(
                    isFull ? theme.warning : theme.accent,
                    style: StrokeStyle(lineWidth: 2, dash: isFull ? [8, 6] : []))
                    .padding(.vertical, inset)
                    .padding(.horizontal, Theme.Metrics.surfaceTopRadius.expanded + inset)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct TrayDropArea: NSViewRepresentable {
    let module: TrayModule

    func makeNSView(context: Context) -> TrayDropView {
        TrayDropView(module: module)
    }

    func updateNSView(_ view: TrayDropView, context: Context) {}

    static func dismantleNSView(_ view: TrayDropView, coordinator: ()) {
        // Its tab is going, perhaps in the middle of a drag.
        view.module?.dragEnded()
    }
}

/// The one drop destination. AppKit, because file promises need it. It lets every click through,
/// and drags are looked for by frame, not by hit test, so they still find it.
final class TrayDropView: NSView {
    private(set) weak var module: TrayModule?
    /// What the drag over the view carries, read once for each drag.
    private var carried: (drag: Int, urls: Bool, promises: Bool)?

    init(module: TrayModule) {
        self.module = module
        super.init(frame: .zero)
        registerForDraggedTypes(
            [.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        track(sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        track(sender)
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        module?.dragEnded()
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        module?.dragEnded()
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        defer { module?.dragEnded() }
        guard let module, let zone = zone(of: sender), zone != .full, operation(for: sender, on: zone) != []
        else { return false }
        // Read again here: promises are called in on receivers read during the drop.
        let content = Self.content(of: sender.draggingPasteboard)
        guard !content.urls.isEmpty || !content.promises.isEmpty else { return false }
        module.drop(urls: content.urls, promises: content.promises, on: zone)
        return true
    }

    private func track(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let zone = zone(of: sender)
        let operation = operation(for: sender, on: zone)
        // A refusal for lack of room is shown. Other refusals show nothing.
        module?.dragMoved(to: operation != [] || zone == .full ? zone : nil)
        return operation
    }

    private func carried(by sender: any NSDraggingInfo) -> (drag: Int, urls: Bool, promises: Bool) {
        if let carried, carried.drag == sender.draggingSequenceNumber { return carried }
        let content = Self.content(of: sender.draggingPasteboard)
        let new = (sender.draggingSequenceNumber, !content.urls.isEmpty, !content.promises.isEmpty)
        carried = new
        return new
    }

    /// Nil where nothing is taken: a drag without files, an AirDrop target that cannot send, and the
    /// tray under a drag of its own item.
    private func zone(of sender: any NSDraggingInfo) -> TrayDropZone? {
        let carried = carried(by: sender)
        guard let module, carried.urls || carried.promises else { return nil }
        if let target = module.airDropArea, target.window === window,
            target.bounds.contains(target.convert(sender.draggingLocation, from: nil))
        {
            guard module.isAirDropAvailable else { return nil }
            // Real files are sent from where they are. Promised ones need room on the tray.
            return !carried.urls && module.store.isFull ? .full : .airDrop
        }
        if sender.draggingSource as? TrayDragSource === module.dragSource { return nil }
        return module.store.isFull ? .full : .tray
    }

    /// Never a move or a delete, which would let the source remove the original.
    private func operation(for sender: any NSDraggingInfo, on zone: TrayDropZone?) -> NSDragOperation {
        guard zone == .tray || zone == .airDrop else { return [] }
        let allowed = sender.draggingSourceOperationMask
        return [NSDragOperation.copy, .generic, .link].first { allowed.contains($0) } ?? []
    }

    /// Files and promises only. A link that a browser promises as a location file is still a link.
    private static func content(of pasteboard: NSPasteboard) -> (urls: [URL], promises: [NSFilePromiseReceiver]) {
        let objects = pasteboard.readObjects(
            forClasses: [NSFilePromiseReceiver.self, NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        let promises = objects.compactMap { $0 as? NSFilePromiseReceiver }.filter { promise in
            !promise.fileTypes.contains { UTType($0)?.conforms(to: .internetLocation) == true }
        }
        return (objects.compactMap { $0 as? URL }, promises)
    }
}
