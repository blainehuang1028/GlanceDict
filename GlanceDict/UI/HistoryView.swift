import AppKit
import SwiftData
import SwiftUI

/// Lookups grouped into today, yesterday and earlier, filtered by text and by time.
/// 选择 switches to an edit mode where rows are checked for deletion instead of opened.
struct HistoryView: View {
    @EnvironmentObject private var store: RecordStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let records: [LookupRecord]
    let vocabulary: [VocabularyItem]
    let lookUp: (LookupRecord) -> Void
    @State private var filter = ""
    @State private var period: HistoryPeriod = .all
    @State private var visibleCount = 30
    @State private var isSelecting = false
    @State private var selection = ListSelection<PersistentIdentifier>()
    @State private var isConfirmingDelete = false
    @State private var selectAllRequests = 0
    @State private var selectAllMonitor: Any?

    var body: some View {
        let filtered = HistoryFilter.records(records, matching: filter, in: period)
        let shown = Array(filtered.prefix(visibleCount))
        PageScaffold(title: "历史") {
            FilterField(placeholder: "筛选历史", text: $filter)
            periodMenu
            if !isSelecting {
                Button("选择") { setSelecting(true) }
                    .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
                    .disabled(filtered.isEmpty)
            }
        } content: {
            let groups = Self.groups(of: shown)
            if groups.isEmpty {
                EmptyState(symbol: records.isEmpty ? "clock" : "magnifyingglass",
                           title: records.isEmpty ? "还没有记录" : "没有匹配的记录",
                           message: records.isEmpty ? "查过的单词和句子会出现在这里。" : "试试其他关键词，或调整筛选条件。")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(groups, id: \.title) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(group.title)
                                    Spacer()
                                    Text("\(group.records.count) 条").monospacedDigit()
                                }
                                .appFont(size: 12)
                                .foregroundStyle(GD.Palette.text3)
                                .padding(.horizontal, 4)
                                CardList(items: group.records) {
                                    row(for: $0, showsDate: group.showsDate, order: filtered)
                                }
                            }
                        }
                        LoadMoreButton(shown: shown.count, total: filtered.count) { visibleCount += 30 }
                    }
                    .pageColumn()
                    .padding(.bottom, isSelecting ? 96 : 28)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if isSelecting { actionBar(filtered: filtered, shown: shown).transition(Motion.reveal(reducesMotion)) }
        }
        .onChange(of: filter) { filterChanged() }
        .onChange(of: period) { filterChanged() }
        .onChange(of: isSelecting) { _, isOn in isOn ? startSelectAllShortcut() : stopSelectAllShortcut() }
        .onChange(of: selectAllRequests) { selection.selectAll(filtered.map(\.persistentModelID)) }
        .onDisappear(perform: stopSelectAllShortcut)
        .confirmationDialog("删除 \(checked(in: filtered).count) 条查询记录？", isPresented: $isConfirmingDelete) {
            Button("删除", role: .destructive) {
                if store.delete(checked(in: filtered)) { setSelecting(false) }
            }
        } message: {
            Text("生词本不受影响。删除后无法撤销。"
                 + (store.isSyncEnabledAtLaunch ? "已开启 iCloud 同步的其他 Mac 上也会删除。" : ""))
        }
    }

    // MARK: Filters

    private var periodMenu: some View {
        Menu {
            Picker("时间", selection: $period) {
                ForEach(HistoryPeriod.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            MenuLabel(title: period.rawValue, isActive: period != .all)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 4)
    }

    /// Checked rows that left the filter would be deleted unseen, so a new filter starts a new selection.
    private func filterChanged() {
        visibleCount = 30
        selection.clear()
    }

    // MARK: Selection

    /// Checked records still in the list; rows deleted on another Mac drop out on their own.
    private func checked(in filtered: [LookupRecord]) -> [LookupRecord] {
        filtered.filter { selection.ids.contains($0.persistentModelID) }
    }

    private func setSelecting(_ isOn: Bool) {
        withAnimation(Motion.change(reducesMotion)) {
            isSelecting = isOn
            selection.clear()
        }
    }

    /// While selecting, ⌘A checks every filtered row, loaded or not. A text field keeps ⌘A for its own text, so the
    /// key is only taken when no text is being edited.
    private func startSelectAllShortcut() {
        stopSelectAllShortcut()
        selectAllMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers == "a",
                  let window = event.window, !(window is NSPanel), !(window.firstResponder is NSText)
            else { return event }
            selectAllRequests += 1
            return nil
        }
    }

    private func stopSelectAllShortcut() {
        if let selectAllMonitor { NSEvent.removeMonitor(selectAllMonitor) }
        selectAllMonitor = nil
    }

    private func click(_ record: LookupRecord, order: [LookupRecord]) {
        if NSEvent.modifierFlags.contains(.shift) {
            selection.extend(to: record.persistentModelID, in: order.map(\.persistentModelID))
        } else {
            selection.toggle(record.persistentModelID)
        }
    }

    private func actionBar(filtered: [LookupRecord], shown: [LookupRecord]) -> some View {
        let checkedCount = checked(in: filtered).count
        let checkedShown = shown.filter { selection.ids.contains($0.persistentModelID) }.count
        let isAllChecked = checkedCount == filtered.count && checkedCount > 0
        let selectAll = { selection.selectAll(filtered.map(\.persistentModelID)) }
        return HStack(spacing: 10) {
            Text(HistoryFilter.selectionSummary(selected: checkedCount, notShown: checkedCount - checkedShown))
                .appFont(size: 13).monospacedDigit().foregroundStyle(GD.Palette.text2)
                .padding(.trailing, 6)
            Button(isAllChecked ? "取消全选" : "全选") { isAllChecked ? selection.clear() : selectAll() }
                .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
            Button("删除") { isConfirmingDelete = true }
                .buttonStyle(ActionButtonStyle(size: .compact))
                .disabled(checkedCount == 0)
            Button("完成") { setSelecting(false) }
                .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Capsule().fill(GD.Palette.card).shadow(color: GD.Palette.composerShadow, radius: 12, y: 4))
        .overlay(Capsule().strokeBorder(GD.Palette.line))
        .padding(.bottom, 20)
    }

    private func row(for record: LookupRecord, showsDate: Bool, order: [LookupRecord]) -> some View {
        let isSaved = vocabulary.contains { $0.word.caseInsensitiveCompare(record.text) == .orderedSame }
        let isChecked = selection.ids.contains(record.persistentModelID)
        return HStack(spacing: 12) {
            Button { isSelecting ? click(record, order: order) : lookUp(record) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if isSelecting {
                        Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                            .appFont(size: 15)
                            .foregroundStyle(isChecked ? GD.Palette.ink : GD.Palette.text3)
                            .transition(Motion.reveal(reducesMotion))
                    }
                    Text(record.text).appFont(size: 15, weight: .semibold).foregroundStyle(GD.Palette.text)
                        .lineLimit(1)
                    Text(record.meaning.cjkSpaced).appFont(size: 13).foregroundStyle(GD.Palette.text2).lineLimit(1)
                    Spacer(minLength: 12)
                    Text(showsDate ? record.date.formatted(.dateTime.month().day())
                         : record.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                        .appFont(size: 12).monospacedDigit().foregroundStyle(GD.Palette.text3)
                        .fixedSize()
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelecting && isChecked ? .isSelected : [])
            if record.kind == .word && !isSelecting {
                Button {
                    if isSaved {
                        store.removeVocabulary(word: record.text)
                    } else {
                        store.addVocabulary(word: record.text, phonetic: record.phonetic, meaning: record.meaning)
                    }
                } label: {
                    Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(IconButtonStyle(isActive: isSaved))
                .disabled(!isSaved && record.meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help(isSaved ? "移出生词本" : "加入生词本")
                .accessibilityLabel(isSaved ? "移出生词本" : "加入生词本")
            } else {
                Color.clear.frame(width: 28)
            }
        }
        .padding(.leading, isSelecting ? 16 : 24).padding(.trailing, 16)
        .frame(height: 52)
        .background(isChecked ? GD.Palette.selection : .clear)
        .contextMenu {
            Button("在浮窗中查询") { AppCoordinator.shared?.lookUp(record.text) }
            Button("删除这条记录", role: .destructive) { store.delete(record) }
        }
    }

    struct Group {
        var title: String
        var showsDate: Bool
        var records: [LookupRecord]
    }

    static func groups(of records: [LookupRecord], calendar: Calendar = .current, now: Date = Date()) -> [Group] {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday)!
        let groups = [
            Group(title: "今天", showsDate: false, records: records.filter { $0.date >= startOfToday }),
            Group(title: "昨天", showsDate: false,
                  records: records.filter { $0.date >= startOfYesterday && $0.date < startOfToday }),
            Group(title: "更早", showsDate: true, records: records.filter { $0.date < startOfYesterday }),
        ]
        return groups.filter { !$0.records.isEmpty }
    }
}
