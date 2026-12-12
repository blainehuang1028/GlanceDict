import Foundation

/// The 历史 page's time menu. Days start at local midnight; 最近 7 天 is today and the six days before it.
enum HistoryPeriod: String, CaseIterable, Identifiable {
    case all = "全部时间", today = "今天", week = "最近 7 天", month = "最近 30 天"

    var id: String { rawValue }

    /// The earliest moment inside the period; nil for 全部时间.
    func start(now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .all: return nil
        case .today: return today
        case .week: return calendar.date(byAdding: .day, value: -6, to: today)
        case .month: return calendar.date(byAdding: .day, value: -29, to: today)
        }
    }
}

enum HistoryFilter {
    /// Records inside the period whose text or meaning contains `text`. Both filters apply at once.
    static func records(_ records: [LookupRecord], matching text: String, in period: HistoryPeriod,
                        now: Date = Date(), calendar: Calendar = .current) -> [LookupRecord] {
        let start = period.start(now: now, calendar: calendar)
        return records.filter { record in
            if let start, record.date < start { return false }
            return text.isEmpty || record.text.localizedCaseInsensitiveContains(text)
                || record.meaning.localizedCaseInsensitiveContains(text)
        }
    }

    /// The action bar's count. ⌘A also checks rows not loaded yet, so those are counted separately.
    static func selectionSummary(selected: Int, notShown: Int) -> String {
        notShown > 0 ? "已选 \(selected) 条（\(notShown) 条未显示）" : "已选 \(selected) 条"
    }
}

/// Checked rows in an edit mode. A click toggles one row and makes it the anchor; a Shift-click checks every row
/// from the anchor to the clicked one, in list order, and keeps rows that were already checked.
struct ListSelection<ID: Hashable> {
    private(set) var ids: Set<ID> = []
    private var anchor: ID?

    mutating func toggle(_ id: ID) {
        if ids.remove(id) == nil { ids.insert(id) }
        anchor = id
    }

    /// Without an anchor still in the list, behaves like a plain click.
    mutating func extend(to id: ID, in order: [ID]) {
        guard let anchor, let from = order.firstIndex(of: anchor), let to = order.firstIndex(of: id) else {
            toggle(id)
            return
        }
        ids.formUnion(order[min(from, to)...max(from, to)])
    }

    mutating func selectAll(_ all: [ID]) {
        ids = Set(all)
        anchor = nil
    }

    mutating func clear() {
        self = ListSelection()
    }
}
