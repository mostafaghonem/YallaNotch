import SwiftUI

extension View {
    /// For a row that scrolls sideways: fades what is cut at an end where there is more to scroll
    /// to, and only there. A mask, so that it works on any surface.
    func fadesCutEnds() -> some View {
        modifier(FadedEnds())
    }
}

private struct FadedEnds: ViewModifier {
    private static let width: CGFloat = 16

    private struct Cut: Equatable {
        var before = false
        var after = false
    }

    @State private var cut = Cut()
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Cut.self) { geometry in
                // A row that fits has nothing to scroll to, wherever it rests: right to left, it
                // rests away from zero.
                let scrolls = geometry.contentSize.width > geometry.containerSize.width + 1
                return Cut(
                    before: scrolls && geometry.visibleRect.minX > 1,
                    after: scrolls && geometry.visibleRect.maxX < geometry.contentSize.width - 1)
            } action: { _, new in
                cut = new
            }
            .mask {
                // Black stands for what is kept: only its opacity counts.
                HStack(spacing: 0) {
                    end(isFaded: isMirrored ? cut.after : cut.before, from: .leading, to: .trailing)
                    Color.black
                    end(isFaded: isMirrored ? cut.before : cut.after, from: .trailing, to: .leading)
                }
                // A gradient's points are not mirrored with the layout, so the mask is laid out
                // by left and right.
                .environment(\.layoutDirection, .leftToRight)
            }
    }

    private var isMirrored: Bool { layoutDirection == .rightToLeft }

    private func end(isFaded: Bool, from outer: UnitPoint, to inner: UnitPoint) -> some View {
        LinearGradient(colors: [isFaded ? .clear : .black, .black], startPoint: outer, endPoint: inner)
            .frame(width: Self.width)
    }
}
