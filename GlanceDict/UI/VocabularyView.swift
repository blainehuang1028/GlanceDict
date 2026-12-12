import SwiftUI
import UniformTypeIdentifiers

/// The vocabulary as cards or a list, filtered by review state, by tag and by text in the word or meaning.
struct VocabularyView: View {
    enum Filter: Hashable { case all, due, mastered }
    enum Layout: String { case grid, list }
    enum Sort: String, CaseIterable, Identifiable {
        case recent = "最近添加", alphabetical = "字母顺序", due = "下次复习"
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: RecordStore
    let items: [VocabularyItem]
    let records: [LookupRecord]
    let lookUp: (VocabularyItem) -> Void
    let startReview: () -> Void
    @State private var filter: Filter = .all
    @State private var query = ""
    @State private var visibleCount = 30
    @State private var sort: Sort = .recent
    /// nil shows every tag.
    @State private var tagFilter: String?
    @State private var taggingItem: VocabularyItem?
    @State private var newTag = ""
    @AppStorage("vocabularyLayout") private var layout: Layout = .grid
    @AppStorage(AppSettings.fontSizeKey) private var bodySize = AppSettings.defaultFontSize
    @State private var exportMethod: VocabularyExportSheet.Method?
    @State private var isManagingTags = false
    @State private var exportError: String?

    var body: some View {
        PageScaffold(title: "生词本") {
            Text(isNarrowed ? "\(visibleItems.count) / \(items.count) 个生词" : "\(items.count) 个生词").appFont(size: 13).foregroundStyle(GD.Palette.text3)
            FilterField(placeholder: "筛选生词", text: $query)
            exportMenu
            Button("开始复习", action: startReview)
                .buttonStyle(ActionButtonStyle(size: .compact))
                .disabled(items.isEmpty)
        } content: {
            if items.isEmpty {
                EmptyState(symbol: "bookmark", title: "生词本是空的",
                           message: "查词时点「加入生词本」，之后可以在「复习」里按间隔复习。")
                    .frame(maxHeight: .infinity)
            } else {
                controls.pageColumn().padding(.bottom, 16)
                ScrollView {
                    VStack(spacing: 16) {
                        if visibleItems.isEmpty {
                            EmptyState(symbol: "magnifyingglass", title: "没有匹配的生词",
                                       message: "试试其他关键词，或调整筛选条件。")
                        } else if layout == .grid { grid } else { list }
                        LoadMoreButton(shown: min(visibleCount, visibleItems.count), total: visibleItems.count) { visibleCount += 30 }
                    }
                    .pageColumn()
                    .padding(.bottom, 28)
                }
            }
        }
        .onChange(of: filter) { visibleCount = 30 }
        .onChange(of: sort) { visibleCount = 30 }
        .onChange(of: query) { visibleCount = 30 }
        .onChange(of: tagFilter) { visibleCount = 30 }
        .onChange(of: allTags) { if let tagFilter, !allTags.contains(tagFilter) { self.tagFilter = nil } }
        .sheet(item: $exportMethod) { VocabularyExportSheet(method: $0, records: records, vocabulary: items) }
        .sheet(isPresented: $isManagingTags) {
            VocabularyTagsSheet(vocabulary: items, tagFilter: $tagFilter).environmentObject(store)
        }
        .alert("新建标签", isPresented: Binding(get: { taggingItem != nil }, set: { if !$0 { taggingItem = nil } })) {
            TextField("标签名", text: $newTag)
            Button("添加") {
                if let taggingItem { store.setTags(taggingItem.tags + [newTag], for: taggingItem) }
                newTag = ""
            }
            Button("取消", role: .cancel) { newTag = "" }
        } message: {
            Text("给「\(taggingItem?.word ?? "")」加一个标签。")
        }
        .alert("导出失败", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("好") {}
        } message: {
            Text(exportError ?? "")
        }
    }

    // MARK: Controls

    private var exportMenu: some View {
        Menu {
            Button("推送到 Anki…") { exportMethod = .anki }
            Button("Anki 导入文件（TSV）…") { exportMethod = .tsv }
            Button("CSV 文件…") { exportCSV() }
            Button("推送到 flomo…") { exportMethod = .flomo }
        } label: {
            Label("导出", systemImage: "square.and.arrow.up")
                .labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
        .menuIndicator(.hidden)
        .fixedSize()
    }

    /// One row when it fits; with large type the view options move under the review filter.
    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                filterPicker.fixedSize()
                Spacer()
                viewOptions.fixedSize()
            }
            VStack(alignment: .leading, spacing: 10) {
                filterPicker
                viewOptions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var filterPicker: some View {
        let now = Date()
        return SegmentedPicker(selection: $filter, options: [
            .init(value: .all, title: "全部", count: items.count),
            .init(value: .due, title: "待复习", count: items.filter { Self.status(of: $0, now: now) == .due }.count),
            .init(value: .mastered, title: "已掌握",
                  count: items.filter { Self.status(of: $0, now: now) == .mastered }.count),
        ])
    }

    private var viewOptions: some View {
        HStack(spacing: 0) {
            if !allTags.isEmpty { tagMenu }
            Menu {
                Picker("排序", selection: $sort) {
                    ForEach(Sort.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                MenuLabel(title: sort.rawValue)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.trailing, 12)
            SegmentedPicker(selection: $layout, options: [
                .init(value: .grid, symbol: "square.grid.2x2", accessibilityName: "卡片视图"),
                .init(value: .list, symbol: "list.bullet", accessibilityName: "列表视图"),
            ])
        }
    }

    private var allTags: [String] { VocabularyItem.allTags(in: items) }

    private var tagMenu: some View {
        Menu {
            Picker("标签", selection: $tagFilter) {
                Text("全部标签").tag(String?.none)
                ForEach(allTags, id: \.self) { Text($0).tag(String?.some($0)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("管理标签…") { isManagingTags = true }
        } label: {
            MenuLabel(title: tagFilter ?? "全部标签", isActive: tagFilter != nil)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.trailing, 12)
    }

    // MARK: Content

    private var isNarrowed: Bool { !query.isEmpty || tagFilter != nil || filter != .all }

    private var visibleItems: [VocabularyItem] {
        let now = Date()
        let filtered = items.filter { item in
            guard query.isEmpty || Self.matches(item, query: query) else { return false }
            if let tagFilter, !item.hasTag(tagFilter) { return false }
            switch filter {
            case .all: return true
            case .due: return Self.status(of: item, now: now) == .due
            case .mastered: return Self.status(of: item, now: now) == .mastered
            }
        }
        switch sort {
        case .recent: return filtered.sorted { $0.addedAt > $1.addedAt }
        case .alphabetical: return filtered.sorted { $0.word.localizedCaseInsensitiveCompare($1.word) == .orderedAscending }
        case .due: return filtered.sorted { $0.dueAt < $1.dueAt }
        }
    }

    static func matches(_ item: VocabularyItem, query: String) -> Bool {
        item.word.localizedCaseInsensitiveContains(query) || item.meaning.localizedCaseInsensitiveContains(query)
    }

    private var grid: some View {
        // Large type gets two wider columns so words are not cut short.
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: bodySize >= 18 ? 2 : 3), spacing: 12) {
            ForEach(Array(visibleItems.prefix(visibleCount))) { item in
                Button { lookUp(item) } label: { VocabularyCard(item: item) }
                    .buttonStyle(.plain)
                    .contextMenu { menu(for: item) }
            }
        }
    }

    private var list: some View {
        CardList(items: Array(visibleItems.prefix(visibleCount))) { item in
            Button { lookUp(item) } label: {
                HStack(spacing: 16) {
                    Text(item.word).appFont(size: 18, serif: true).lineLimit(1)
                        .frame(width: 170, alignment: .leading)
                    // Large type drops the phonetic column so the meaning keeps room.
                    if bodySize < 18 {
                        Text(item.phonetic.isEmpty ? "" : "/\(item.phonetic)/")
                            .appFont(size: 12).foregroundStyle(GD.Palette.text3).lineLimit(1)
                            .frame(width: 150, alignment: .leading)
                    }
                    Text(item.meaning.cjkSpaced).appFont(size: 13).foregroundStyle(GD.Palette.text2).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !item.tags.isEmpty { TagsLabel(tags: item.tags).frame(maxWidth: 110, alignment: .trailing) }
                    LevelBars(item: item, barWidth: 16).frame(width: 56, alignment: .leading)
                    StatusLabel(item: item).frame(width: 62, alignment: .trailing)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .frame(minHeight: 42)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { menu(for: item) }
        }
    }

    @ViewBuilder
    private func menu(for item: VocabularyItem) -> some View {
        Button("在浮窗中查询") { AppCoordinator.shared?.lookUp(item.word) }
        Menu("标签") {
            ForEach(allTags, id: \.self) { tag in
                Toggle(tag, isOn: Binding(
                    get: { item.tags.contains(tag) },
                    set: { isOn in store.setTags(isOn ? item.tags + [tag] : item.tags.filter { $0 != tag }, for: item) }))
            }
            if !allTags.isEmpty { Divider() }
            Button("新建标签…") { taggingItem = item }
        }
        Button("移出生词本", role: .destructive) {
            store.removeVocabulary(word: item.word)
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "GlanceDict 生词本 \(TSVExporter.timestamp(Date()).prefix(10)).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            // The byte-order mark makes Excel read the file as UTF-8.
            try ("\u{FEFF}" + TSVExporter.vocabularyCSV(items)).write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            exportError = error.localizedDescription
        }
    }

    // MARK: Review state

    typealias Status = VocabularyItem.Status

    static func status(of item: VocabularyItem, now: Date = Date()) -> Status { item.status(now: now) }

    static func level(of item: VocabularyItem) -> Int { item.level }
}

private struct VocabularyCard: View {
    let item: VocabularyItem
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.word).appFont(size: 21, serif: true).tracking(-0.2).lineLimit(1)
                Spacer(minLength: 8)
                StatusLabel(item: item)
            }
            Text(item.phonetic.isEmpty ? " " : "/\(item.phonetic)/")
                .appFont(size: 12).foregroundStyle(GD.Palette.text3).lineLimit(1)
            Text(item.meaning.cjkSpaced).appFont(size: 13).foregroundStyle(GD.Palette.text2).lineLimit(1)
            HStack(spacing: 8) {
                LevelBars(item: item, barWidth: 18)
                Spacer(minLength: 0)
                TagsLabel(tags: item.tags)
            }
            .frame(height: 14)
            .padding(.top, 6)
        }
        .foregroundStyle(GD.Palette.text)
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous)
            .fill(isHovering ? GD.Palette.field : GD.Palette.card))
        .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
    }
}

/// The text-and-chevron label of the page's plain menus (sort, tag).
private struct TagsLabel: View {
    let tags: [String]

    var body: some View {
        Text(tags.map { "#" + $0 }.joined(separator: " "))
            .appFont(size: 11)
            .foregroundStyle(GD.Palette.text3)
            .lineLimit(1)
            .truncationMode(.tail)
            .accessibilityLabel("标签：" + tags.joined(separator: "、"))
    }
}

private struct StatusLabel: View {
    let item: VocabularyItem

    var body: some View {
        switch VocabularyView.status(of: item) {
        case .due: Text("待复习").appFont(size: 11, weight: .semibold).foregroundStyle(GD.Palette.mark)
        case .mastered: Text("已掌握").appFont(size: 11, weight: .semibold).foregroundStyle(GD.Palette.text2)
        case .learning: EmptyView()
        }
    }
}

private struct LevelBars: View {
    let item: VocabularyItem
    let barWidth: CGFloat

    var body: some View {
        let level = VocabularyView.level(of: item)
        let fill = VocabularyView.status(of: item) == .mastered ? GD.Palette.text2 : GD.Palette.text
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Capsule().fill(index < level ? fill : GD.Palette.track).frame(width: barWidth, height: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("熟练度 \(level) / 3")
    }
}
