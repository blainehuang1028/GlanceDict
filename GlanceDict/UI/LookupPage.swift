import SwiftData
import SwiftUI

/// The main window's 查词 page. Before a lookup: the composer and recent lookups with their meanings.
/// After: a bar with back, the search field and share, over the result.
struct LookupPage: View {
    @ObservedObject var viewModel: LookupViewModel
    let dueCount: Int
    let startReview: () -> Void
    let showHistory: () -> Void
    @Query(sort: \LookupRecord.date, order: .reverse) private var records: [LookupRecord]
    @FocusState private var isSearchFocused: Bool

    private var hasResult: Bool { viewModel.result != nil || viewModel.isLoading }

    var body: some View {
        VStack(spacing: 0) {
            PageToolbar(showsSeparator: false) {
                if hasResult {
                    Button { viewModel.clear() } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(IconButtonStyle())
                        .help("返回")
                        .accessibilityLabel("返回")
                }
                Spacer()
                shareButton
            }
            .overlay { if hasResult { toolbarField } }
            if hasResult {
                LookupContentView(viewModel: viewModel, style: .page) { EmptyView() }
            } else {
                home
            }
        }
        .onAppear { isSearchFocused = true }
        .onDisappear(perform: viewModel.cancelPendingLookup)
        .onChange(of: viewModel.focusRequest) { isSearchFocused = true }
    }

    // MARK: Home

    private var home: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 40) {
                    composer
                    recentLookups
                }
                .frame(maxWidth: GD.Metric.homeMaxWidth)
                .padding(.top, 96 - GD.Metric.toolbarHeight)
                .padding(.bottom, 40)
                .padding(.horizontal, 40)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            if dueCount > 0 { dueReminder.padding(.bottom, 28) }
        }
    }

    private var composer: some View {
        HStack(spacing: 12) {
            TextField("输入单词、中文或一句话", text: $viewModel.inputText)
                .textFieldStyle(.plain)
                .appFont(size: 16)
                .focused($isSearchFocused)
                .onSubmit { viewModel.submitInput() }
            KeyHint(text: "⌘K")
            Button { viewModel.submitInput() } label: {
                Image(systemName: "arrow.up")
                    .appFont(size: 15, weight: .semibold)
                    .foregroundStyle(GD.Palette.onInk)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(GD.Palette.ink))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("查询（回车）")
            .accessibilityLabel("查询")
        }
        .padding(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 10))
        .frame(height: 58)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(GD.Palette.field)
            .shadow(color: GD.Palette.composerShadow, radius: 10, y: 6))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(GD.Palette.line))
    }

    /// The latest lookups as cards, two per row; 查看全部 opens 历史.
    @ViewBuilder
    private var recentLookups: some View {
        let recent = RecentWords.unique(records, limit: 6)
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("最近查过").appFont(size: 12).foregroundStyle(GD.Palette.text3)
                    Spacer()
                    Button("查看全部", action: showHistory)
                        .buttonStyle(.plain)
                        .appFont(size: 12)
                        .foregroundStyle(GD.Palette.text2)
                }
                .padding(.horizontal, 4)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(recent) { record in
                        RecentLookupCard(record: record) { viewModel.lookUp(record) }
                    }
                }
            }
        }
    }

    private var dueReminder: some View {
        HStack(spacing: 8) {
            Circle().fill(GD.Palette.mark).frame(width: 6, height: 6)
            Text("\(dueCount) 个单词待复习").foregroundStyle(GD.Palette.text2)
            Button(action: startReview) { Text("开始复习 →").fontWeight(.medium) }
                .buttonStyle(.plain)
                .foregroundStyle(GD.Palette.text)
        }
        .appFont(size: 13)
    }

    // MARK: Result bar

    private var toolbarField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").appFont(size: 13).foregroundStyle(GD.Palette.text3)
            TextField("输入单词、中文或一句话", text: $viewModel.inputText)
                .textFieldStyle(.plain)
                .appFont(size: 14)
                .focused($isSearchFocused)
                .onSubmit { viewModel.submitInput() }
            if viewModel.isLoading { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: 400)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(GD.Palette.field))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(GD.Palette.line))
        .padding(.horizontal, 72)
    }

    @ViewBuilder
    private var shareButton: some View {
        if let text = shareText {
            ShareLink(item: text) { Image(systemName: "square.and.arrow.up") }
                .buttonStyle(IconButtonStyle())
                .help("分享")
        } else {
            Button {} label: { Image(systemName: "square.and.arrow.up") }
                .buttonStyle(IconButtonStyle())
                .disabled(true)
                .opacity(0.5)
                .help("查词后可以分享释义")
        }
    }

    private var shareText: String? {
        guard let result = viewModel.result else { return nil }
        if let word = result.word, !word.senses.isEmpty {
            return ([word.headword] + word.senses.map(RecordStore.describe)).joined(separator: "\n")
        }
        if let translation = result.translation { return translation.source + "\n" + translation.translated }
        return nil
    }
}

/// A recent lookup on the home page: the text in serif, its phonetic and a two-line meaning.
private struct RecentLookupCard: View {
    let record: LookupRecord
    let lookUp: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: lookUp) {
            VStack(alignment: .leading, spacing: 6) {
                Text(record.text).appFont(size: 21, serif: true).tracking(-0.2)
                    .foregroundStyle(GD.Palette.text)
                    .lineLimit(1)
                Text(record.phonetic.isEmpty ? " " : "/\(record.phonetic)/")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text3).lineLimit(1)
                Text(record.meaning.cjkSpaced).appFont(size: 13).foregroundStyle(GD.Palette.text2)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous)
                .fill(isHovering ? GD.Palette.field : GD.Palette.card))
            .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("查询 \(record.text)")
    }
}
