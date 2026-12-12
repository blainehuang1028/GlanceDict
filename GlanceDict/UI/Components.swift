import SwiftUI

// MARK: - Motion

/// In-place state changes (settings groups, the review card). With 减少动态效果 on, things only fade.
enum Motion {
    static func change(_ reducesMotion: Bool) -> Animation {
        reducesMotion ? .easeInOut(duration: 0.15) : .snappy(duration: 0.25)
    }

    /// Content arriving in place: rises a few points as it fades in.
    static func reveal(_ reducesMotion: Bool) -> AnyTransition {
        reducesMotion ? .opacity : .opacity.combined(with: .offset(y: 6))
    }
}

// MARK: - Buttons

/// Square icon button; hovering shows the selection fill.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 28
    var isActive = false
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appFont(size: 14)
            .foregroundStyle(isActive ? GD.Palette.text : GD.Palette.text2)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(configuration.isPressed || isHovering ? GD.Palette.selection : .clear))
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
    }
}

/// Primary, secondary and outline actions share geometry and typography.
struct ActionButtonStyle: ButtonStyle {
    enum Variant { case primary, secondary, outline }
    var variant: Variant = .primary
    var size: GD.ControlSize = .regular
    var foreground: Color? = nil
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appFont(size: size.fontSize, weight: .medium)
            .foregroundStyle(foreground ?? (variant == .primary ? GD.Palette.onInk : GD.Palette.text))
            .lineLimit(1)
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, 4)
            .frame(minHeight: size.height)
            .background {
                Capsule().fill(variant == .primary ? GD.Palette.ink
                    : variant == .secondary ? GD.Palette.chip : GD.Palette.line)
                    .overlay {
                        if variant == .outline {
                            Capsule().inset(by: 1).fill(GD.Palette.window)
                        }
                    }
            }
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

/// Plays the word in a small outlined circle next to its phonetic.
struct SpeakerButton: View {
    let word: String
    var american = true
    var size: CGFloat = 26

    var body: some View {
        Button { Pronouncer.play(word, american: american) } label: {
            Image(systemName: "speaker.wave.2")
                .appFont(size: size * 0.42)
                .foregroundStyle(GD.Palette.text2)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(GD.Palette.lineStrong))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("播放发音")
        .accessibilityLabel(american ? "播放美式发音" : "播放英式发音")
    }
}

// MARK: - Segmented control

/// The design's segmented control: a track with a raised segment for the selection.
struct SegmentedPicker<Value: Hashable>: View {
    struct Option {
        var value: Value
        var title: String = ""
        var count: Int? = nil
        var symbol: String? = nil
        /// Spoken name for an icon-only option.
        var accessibilityName: String? = nil
    }

    @Binding var selection: Value
    let options: [Option]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == selection
                Button { selection = option.value } label: {
                    HStack(spacing: 5) {
                        if let symbol = option.symbol { Image(systemName: symbol) }
                        if !option.title.isEmpty { Text(option.title) }
                        if let count = option.count {
                            Text("\(count)").monospacedDigit().foregroundStyle(GD.Palette.text3)
                        }
                    }
                    .appFont(size: 13, weight: isOn ? .medium : .regular)
                    .foregroundStyle(isOn ? GD.Palette.text : GD.Palette.text2)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, option.title.isEmpty ? 8 : 12)
                    .padding(.vertical, 3)
                    .frame(minHeight: 24)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isOn ? GD.Palette.segmentOn : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.accessibilityName ?? option.title)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(GD.Palette.segmentTrack))
    }
}

// MARK: - Layout pieces

/// A page's 56 pt bar. Empty space in it drags the window, like a title bar.
struct PageToolbar<Content: View>: View {
    var showsSeparator = true
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .padding(.horizontal, 20)
            .frame(height: GD.Metric.toolbarHeight)
            .frame(maxWidth: .infinity)
            .background(WindowDragArea())
            .overlay(alignment: .bottom) {
                if showsSeparator { Rectangle().fill(GD.Palette.separator).frame(height: 1) }
            }
    }
}

/// Page frame for the library: a drag row level with the traffic lights, then a large left-aligned title
/// (controls on the right), then the content. Every library page uses it so heights and insets match.
/// When large type leaves no room beside the title, the controls move to a second row.
struct PageScaffold<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: GD.Metric.toolbarHeight).background(WindowDragArea())
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    titleText.fixedSize()
                    Spacer(minLength: 12)
                    trailing.fixedSize()
                }
                VStack(alignment: .leading, spacing: 12) {
                    titleText
                    HStack(spacing: 10) { trailing }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .pageColumn()
            .padding(.bottom, GD.Metric.pageTitleBottom)
            content
        }
    }

    private var titleText: some View {
        Text(title).appFont(size: 18, weight: .medium, serif: true, maximumSize: 22)
            .foregroundStyle(GD.Palette.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Centers the view in the shared library column.
    func pageColumn() -> some View {
        frame(maxWidth: GD.Metric.pageMaxWidth)
            .padding(.horizontal, GD.Metric.pageInset)
            .frame(maxWidth: .infinity)
    }
}

/// The toolbar's filter box, shared by 历史 and 生词本.
struct FilterField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").appFont(size: 12).foregroundStyle(GD.Palette.text3)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .appFont(size: 13)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .frame(width: 220)
        .frame(minHeight: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(GD.Palette.chip))
    }
}

/// A plain menu title with a chevron, for the filter menus on 历史 and 生词本. Active means a filter is on.
struct MenuLabel: View {
    let title: String
    var isActive = false

    var body: some View {
        HStack(spacing: 4) {
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").appFont(size: 9, weight: .semibold)
        }
        .appFont(size: 13, weight: isActive ? .medium : .regular)
        .foregroundStyle(isActive ? GD.Palette.text : GD.Palette.text2)
    }
}

/// ⌘K and other keyboard hints.
struct KeyHint: View {
    let text: String

    var body: some View {
        Text(text).appFont(size: 11).foregroundStyle(GD.Palette.text3)
    }
}

struct SectionBlock<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).appFont(size: 11, weight: .medium).foregroundStyle(GD.Palette.text3)
            content
        }
    }
}

/// Rows inside a rounded, outlined container with separators between them.
struct CardList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Rectangle().fill(GD.Palette.separator).frame(height: 1) }
                row(item)
            }
        }
        .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).fill(GD.Palette.card))
        .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
        .clipShape(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous))
    }
}

struct NoticeBanner: View {
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(GD.Palette.text2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(size: 12, weight: .semibold).foregroundStyle(GD.Palette.text)
                Text(message).appFont(size: 11).foregroundStyle(GD.Palette.text2)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(GD.Palette.line))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .appFont(size: 30, weight: .light)
                .foregroundStyle(GD.Palette.text3)
            Text(title).appFont(size: 15).foregroundStyle(GD.Palette.text)
            Text(message)
                .appFont(size: 13)
                .foregroundStyle(GD.Palette.text2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

// MARK: - Window dragging

/// Used only over the visible drag handle; result content keeps its normal selection gestures.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
}

/// Explicit batches keep long lists bounded; rows inside each batch are lazy.
struct LoadMoreButton: View {
    let shown: Int
    let total: Int
    let load: () -> Void

    var body: some View {
        if shown < total {
            Button("加载更多 · 已显示 \(shown) / \(total)", action: load)
                .buttonStyle(ActionButtonStyle(variant: .secondary))
                .padding(.vertical, 12)
        }
    }
}
