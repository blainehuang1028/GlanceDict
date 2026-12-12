import SwiftData
import SwiftUI

enum LibrarySection: String, CaseIterable, Identifiable {
    case lookup = "查词"
    case history = "历史"
    case vocabulary = "生词本"
    case review = "复习"
    case settings = "设置"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .lookup: return "magnifyingglass"
        case .history: return "clock"
        case .vocabulary: return "bookmark"
        case .review: return "arrow.clockwise"
        case .settings: return "gearshape"
        }
    }
}

/// The main window: a solid sidebar and the selected page, each page using PageScaffold.
struct LibraryView: View {
    @EnvironmentObject private var store: RecordStore
    @Binding var section: LibrarySection
    @Binding var settingsPane: SettingsPane
    @ObservedObject var lookupViewModel: LookupViewModel
    @Query(sort: \LookupRecord.date, order: .reverse) private var records: [LookupRecord]
    @Query private var vocabulary: [VocabularyItem]

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(section: $section, vocabularyCount: vocabulary.count,
                    dueCount: dueCount, openSearch: openSearch)
                .frame(width: GD.Metric.sidebarWidth)
            Rectangle().fill(GD.Palette.separator).frame(width: 1)
            VStack(spacing: 0) {
                detail
                if let problem = store.storeOpenError {
                    // Stays for the whole run: in temporary mode nothing the user does is kept.
                    NoticeBanner(title: "临时模式", message: problem)
                        .padding(16)
                } else if let problem = store.saveError ?? store.syncProblem {
                    NoticeBanner(title: store.saveError == nil ? "未同步" : "保存失败", message: problem)
                        .padding(16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GD.Palette.window)
        }
        .foregroundStyle(GD.Palette.text)
        .ignoresSafeArea()
        .onAppear { store.removeDuplicateVocabulary() }
    }

    private var dueCount: Int { vocabulary.filter { $0.dueAt <= Date() }.count }

    private func openSearch() {
        section = .lookup
        lookupViewModel.requestFocus()
    }

    private func openLookup(_ text: String) {
        lookupViewModel.lookUp(text)
        section = .lookup
    }

    @ViewBuilder
    private var detail: some View {
        switch section {
        case .lookup:
            LookupPage(viewModel: lookupViewModel, dueCount: dueCount,
                       startReview: { section = .review }, showHistory: { section = .history })
        case .history:
            HistoryView(records: records, vocabulary: vocabulary) { record in
                lookupViewModel.lookUp(record)
                section = .lookup
            }
        case .vocabulary:
            VocabularyView(items: vocabulary, records: records) { item in
                lookupViewModel.lookUp(item.word, forcing: .word, savedMeaning: item.meaning)
                section = .lookup
            } startReview: { section = .review }
        case .review:
            ReviewView(lookUp: openLookup) { section = .lookup }
        case .settings:
            SettingsView(pane: $settingsPane)
        }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @Binding var section: LibrarySection
    let vocabularyCount: Int
    let dueCount: Int
    let openSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The traffic lights sit here; the band drags the window.
            Color.clear.frame(height: GD.Metric.toolbarHeight).background(WindowDragArea())
            brand
            searchButton
            VStack(spacing: 1) {
                ForEach([LibrarySection.history, .vocabulary, .review]) { item in
                    NavRow(item: item, isSelected: section == item) { section = item } trailing: { trailing(for: item) }
                }
            }
            .padding(.horizontal, 12)
            Spacer(minLength: 0)
            settingsRow
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(GD.Palette.sidebar)
    }

    private var brand: some View {
        VStack(alignment: .leading, spacing: 2) {
            // The wordmark is a logo, not reading text: it keeps its size when the reading size changes.
            (Text("GLANCE").foregroundStyle(GD.Palette.text) + Text(" ") + Text("DICT").foregroundStyle(GD.Palette.text3))
                .font(GD.Typeface.serif(19, weight: .medium))
                .tracking(2.4)
                .lineLimit(1)
            Text("一眼词典").font(.system(size: 11)).tracking(1).foregroundStyle(GD.Palette.text3)
        }
        .padding(EdgeInsets(top: 8, leading: GD.Metric.sidebarContentInset, bottom: 22, trailing: GD.Metric.sidebarContentInset))
        .accessibilityElement(children: .combine)
    }

    private var searchButton: some View {
        Button(action: openSearch) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").appFont(size: 14)
                Text("查词").appFont(size: 13, weight: .medium)
                Spacer()
                KeyHint(text: "⌘K")
            }
            .foregroundStyle(GD.Palette.text)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(section == .lookup ? GD.Palette.selection : .clear))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(GD.Palette.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("k")
        .padding(EdgeInsets(top: 0, leading: 12, bottom: 14, trailing: 12))
    }

    @ViewBuilder
    private func trailing(for item: LibrarySection) -> some View {
        switch item {
        case .vocabulary where vocabularyCount > 0:
            Text("\(vocabularyCount)").appFont(size: 12).monospacedDigit().foregroundStyle(GD.Palette.text3)
        case .review where dueCount > 0:
            HStack(spacing: 6) {
                Circle().fill(GD.Palette.mark).frame(width: 6, height: 6)
                Text("\(dueCount)").appFont(size: 12).monospacedDigit().foregroundStyle(GD.Palette.text3)
            }
            .accessibilityLabel("\(dueCount) 个待复习")
        default:
            EmptyView()
        }
    }

    private var settingsRow: some View {
        HStack {
            Spacer()
            // Settings lives at the bottom, outside the navigation list, as in DESIGN.md.
            Button { section = .settings } label: { Image(systemName: "gearshape") }
                .buttonStyle(IconButtonStyle(size: 30, isActive: section == .settings))
                .help("设置")
                .accessibilityLabel("设置")
                .accessibilityAddTraits(section == .settings ? .isSelected : [])
        }
        .padding(EdgeInsets(top: 12, leading: GD.Metric.sidebarContentInset, bottom: 14, trailing: GD.Metric.sidebarInset))
    }
}

private struct NavRow<Trailing: View>: View {
    let item: LibrarySection
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let trailing: Trailing
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: item.symbol).appFont(size: 14).frame(width: 16)
                Text(item.rawValue).appFont(size: 13, weight: isSelected ? .medium : .regular)
                Spacer()
                trailing
            }
            .foregroundStyle(isSelected ? GD.Palette.text : GD.Palette.text2)
            .padding(.horizontal, 10)
            .frame(height: GD.Metric.navRowHeight)
            .background(RoundedRectangle(cornerRadius: GD.Metric.navRowRadius, style: .continuous)
                .fill(isSelected || isHovering ? GD.Palette.selection : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

enum RecentWords {
    /// Most recent first, each text once regardless of case.
    static func unique(_ records: [LookupRecord], limit: Int) -> [LookupRecord] {
        var seen = Set<String>()
        var latest: [LookupRecord] = []
        for record in records where seen.insert(record.text.lowercased()).inserted {
            latest.append(record)
            if latest.count == limit { break }
        }
        return latest
    }
}
