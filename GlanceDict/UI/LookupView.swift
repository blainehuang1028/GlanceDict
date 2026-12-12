import SwiftUI

/// The floating panel: a top bar (the only place that drags the window), the search field,
/// the source rail with the result, and a footer.
struct LookupView: View {
    @ObservedObject var viewModel: LookupViewModel
    let close: () -> Void
    let openInMainWindow: (String) -> Void
    /// Called with the height the panel needs to show everything without scrolling.
    let fitHeight: (CGFloat) -> Void
    @FocusState private var isSearchFocused: Bool
    @State private var barsHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0

    private static let footerHeight: CGFloat = 41

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                topBar
                searchBar.padding(EdgeInsets(top: 0, leading: 14, bottom: 12, trailing: 14))
                Rectangle().fill(GD.Palette.separator).frame(height: 1)
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { barsHeight = $0 }
            LookupContentView(viewModel: viewModel, style: .panel, fitHeight: { contentHeight = $0 }) {
                EmptyState(symbol: "character.book.closed", title: "GlanceDict",
                           message: "连按两次 ⌘C 查剪贴板，⌥D 查选中文本。")
                    .padding(.top, 24)
            }
            if let result = viewModel.result {
                Rectangle().fill(GD.Palette.separator).frame(height: 1)
                LookupFooter(viewModel: viewModel, result: result) { openInMainWindow(result.query.text) }
            }
        }
        .foregroundStyle(GD.Palette.text)
        .background(GD.Palette.window)
        // The hidden title bar would otherwise push the content down.
        .ignoresSafeArea()
        .onChange(of: idealHeight) { _, height in fitHeight(height) }
        .onChange(of: viewModel.focusRequest) { isSearchFocused = true }
        .onAppear { isSearchFocused = viewModel.result == nil }
    }

    private var idealHeight: CGFloat {
        barsHeight + contentHeight + (viewModel.result == nil ? 0 : Self.footerHeight)
    }

    // MARK: Bars

    /// Drag the window by this bar only, so selecting text below never moves it.
    private var topBar: some View {
        HStack(spacing: 0) {
            Button(action: close) { Image(systemName: "xmark") }
                .buttonStyle(IconButtonStyle())
                .keyboardShortcut(.cancelAction)
                .help("关闭（Esc）")
            Spacer()
            Button { viewModel.isPinned.toggle() } label: {
                Label(viewModel.isPinned ? "已固定" : "固定", systemImage: viewModel.isPinned ? "pin.fill" : "pin")
            }
            .buttonStyle(ActionButtonStyle(variant: viewModel.isPinned ? .primary : .secondary, size: .compact))
            .keyboardShortcut("p", modifiers: .command)
            .help(viewModel.isPinned ? "取消置顶（⌘P）" : "置顶，浮在所有窗口上面（⌘P）")
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
        .background(WindowDragArea())
        .overlay {
            Capsule().fill(GD.Palette.lineStrong).frame(width: 36, height: 4)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var searchBar: some View {
        let isTranslating = viewModel.result?.query.kind == .sentence
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").appFont(size: 14).foregroundStyle(GD.Palette.text3)
            TextField("查词或翻译", text: $viewModel.inputText)
                .textFieldStyle(.plain)
                .appFont(size: 16)
                .focused($isSearchFocused)
                .onSubmit { viewModel.submitInput() }
            if viewModel.isLoading { ProgressView().controlSize(.small) }
            Button { viewModel.toggleKind() } label: {
                Text("译")
                    .appFont(size: 13, weight: .medium)
                    .foregroundStyle(isTranslating ? GD.Palette.onInk : GD.Palette.text2)
                    .frame(width: 28, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isTranslating ? GD.Palette.ink : GD.Palette.chip))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.result == nil)
            .help(isTranslating ? "改为查词" : "改为翻译整句")
            .accessibilityLabel(isTranslating ? "改为查词" : "改为翻译")
        }
        .padding(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 7))
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(GD.Palette.field))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(GD.Palette.line))
    }
}
