import SwiftUI

/// The result with its source switcher. The panel puts sources in a 64 pt rail; the page, where the
/// design shows only the main entry, offers them as a segmented control above it.
struct LookupContentView<Idle: View>: View {
    @ObservedObject var viewModel: LookupViewModel
    let style: LookupStyle
    var fitHeight: (CGFloat) -> Void = { _ in }
    @ViewBuilder var idle: Idle
    @State private var selectedSource: String?

    var body: some View {
        let sources = viewModel.result.map(LookupSourceLabel.all) ?? []
        HStack(alignment: .top, spacing: 0) {
            if style == .panel, !sources.isEmpty {
                rail(sources)
                Rectangle().fill(GD.Palette.separator).frame(width: 1)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if style == .page, sources.count > 1 {
                            SegmentedPicker(selection: $selectedSource, options: sources.map {
                                .init(value: $0.id, title: "\($0.name) · \($0.kind)")
                            })
                        }
                        LookupResultView(viewModel: viewModel, style: style, systemEntryID: selectedSource) { idle }
                    }
                    .frame(maxWidth: style == .page ? GD.Metric.contentMaxWidth : .infinity, alignment: .leading)
                    .padding(style == .page ? EdgeInsets(top: 36, leading: 64, bottom: 36, trailing: 64)
                             : EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20))
                    .frame(maxWidth: .infinity, alignment: .top)
                    .id("sourceTop")
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                        fitHeight(max($0, CGFloat(sources.count) * 58 + 16))
                    }
                }
                .modifier(DictionaryScrollbar())
                .scrollContentBackground(.hidden)
                .defaultScrollAnchor(.top, for: .sizeChanges)
                .onChange(of: selectedSource) { scroll.scrollTo("sourceTop", anchor: .top) }
            }
        }
        .alert("保存失败", isPresented: Binding(
            get: { viewModel.vocabularySaveError != nil },
            set: { if !$0 { viewModel.vocabularySaveError = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            if let error = viewModel.vocabularySaveError { Text(error) }
        }
        .onChange(of: viewModel.result?.query.text) { selectedSource = nil }
        .onChange(of: viewModel.result?.query.kind) { selectedSource = nil }
    }

    private func rail(_ sources: [LookupSourceLabel]) -> some View {
        VStack(spacing: 4) {
            ForEach(sources, id: \.self) { source in
                let isSelected = selectedSource == source.id
                Button { selectedSource = source.id } label: {
                    VStack(spacing: 2) {
                        Text(source.name).appFont(size: 13, weight: .medium)
                            .foregroundStyle(isSelected ? GD.Palette.text : GD.Palette.text2)
                        Text(source.kind).appFont(size: 10).foregroundStyle(GD.Palette.text3)
                    }
                    .lineLimit(1)
                    .frame(width: 52, height: 54)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? GD.Palette.selection : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(source.fullName)
                .accessibilityLabel(source.fullName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 12)
        .frame(width: GD.Metric.panelRailWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(GD.Palette.rail)
    }
}
