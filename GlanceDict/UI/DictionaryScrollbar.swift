import SwiftUI

/// A quiet, draggable indicator over the existing native scrolling content.
struct DictionaryScrollbar: ViewModifier {
    @State private var position = ScrollPosition()
    @State private var metrics = Metrics()
    @State private var isHovering = false

    private struct Metrics: Equatable {
        var height: CGFloat = 0
        var content: CGFloat = 0
        var offset: CGFloat = 0
        var range: CGFloat { max(0, content - height) }
        var thumb: CGFloat { min(height, max(28, height * height / max(content, 1))) }
        var travel: CGFloat { max(0, height - thumb) }
        var fraction: CGFloat { min(1, max(0, offset / max(range, 1))) }
    }

    func body(content: Content) -> some View {
        content
            .scrollIndicators(.never)
            .scrollPosition($position)
            .onScrollGeometryChange(for: Metrics.self) { geometry in
                Metrics(height: geometry.containerSize.height,
                        content: geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom,
                        offset: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, value in metrics = value }
            .overlay(alignment: .trailing) {
                if metrics.range > 1 {
                    Capsule()
                        .fill(GD.Palette.text3.opacity(isHovering ? 0.8 : 0.4))
                        .frame(width: isHovering ? 5 : 3, height: metrics.thumb)
                        .offset(y: metrics.travel * metrics.fraction)
                        .frame(width: 16, height: metrics.height, alignment: .top)
                        .contentShape(Rectangle())
                        .onHover { isHovering = $0 }
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            let fraction = (value.location.y - metrics.thumb / 2) / max(metrics.travel, 1)
                            position.scrollTo(y: min(1, max(0, fraction)) * metrics.range)
                        })
                        .accessibilityLabel("滚动释义")
                        .accessibilityValue("\(Int(metrics.fraction * 100))%")
                        .accessibilityAdjustableAction { direction in
                            let delta = direction == .increment ? metrics.height * 0.8 : -metrics.height * 0.8
                            position.scrollTo(y: min(metrics.range, max(0, metrics.offset + delta)))
                        }
                }
            }
    }
}
