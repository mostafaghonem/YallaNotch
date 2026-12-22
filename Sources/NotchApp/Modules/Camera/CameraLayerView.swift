import AppKit
import SwiftUI

/// A layer as a view, cut to a rounded rectangle by the layer tree itself, so that its shape does
/// not depend on SwiftUI clipping a platform view. It never takes the pointer.
struct CameraLayerView: NSViewRepresentable {
    let cornerRadius: CGFloat
    let makeLayer: () -> CALayer
    /// Called once the layer is in its view, and on every update of it.
    let updateLayer: (CALayer) -> Void
    let dismantleLayer: (CALayer) -> Void

    func makeNSView(context: Context) -> HostView {
        let view = HostView(content: makeLayer(), cornerRadius: cornerRadius)
        view.dismantle = dismantleLayer
        return view
    }

    func updateNSView(_ view: HostView, context: Context) {
        view.cornerRadius = cornerRadius
        updateLayer(view.content)
    }

    static func dismantleNSView(_ view: HostView, coordinator: ()) {
        view.dismantle?(view.content)
    }

    final class HostView: NSView {
        let content: CALayer
        var dismantle: ((CALayer) -> Void)?
        /// Not the view's own layer, whose clipping AppKit sets to suit the view.
        private let clip = CALayer()

        var cornerRadius: CGFloat {
            get { clip.cornerRadius }
            set { clip.cornerRadius = newValue }
        }

        init(content: CALayer, cornerRadius: CGFloat) {
            self.content = content
            super.init(frame: .zero)
            clip.cornerRadius = cornerRadius
            clip.cornerCurve = .continuous
            clip.masksToBounds = true
            clip.addSublayer(content)
            let root = CALayer()
            root.addSublayer(clip)
            // Set before `wantsLayer`: the view hosts this tree.
            layer = root
            wantsLayer = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            clip.frame = bounds
            content.frame = bounds
            CATransaction.commit()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
