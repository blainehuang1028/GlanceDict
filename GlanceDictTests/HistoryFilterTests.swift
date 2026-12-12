import SwiftData
import XCTest
@testable import GlanceDict

final class HistoryFilterTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 11) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func record(_ text: String, _ date: Date, meaning: String = "") -> LookupRecord {
        let record = LookupRecord(text: text, kind: .word, language: .english, date: date)
        record.meaning = meaning
        return record
    }

    func testPeriodsStartAtLocalMidnight() {
        let now = date(7, 0, 30) // 00:30 Taipei is still Nov 6 in UTC
        XCTAssertNil(HistoryPeriod.all.start(now: now, calendar: calendar))
        XCTAssertEqual(HistoryPeriod.today.start(now: now, calendar: calendar), date(7, 0))
        XCTAssertEqual(HistoryPeriod.week.start(now: now, calendar: calendar), date(1, 0))
        XCTAssertEqual(HistoryPeriod.month.start(now: now, calendar: calendar), date(9, 0, month: 10))
    }

    func testTextAndPeriodApplyTogether() {
        let now = date(7, 12)
        let records = [
            record("happy", date(7, 9), meaning: "快乐的"),
            record("yesterday", date(6, 23, 59)),
            record("glad", date(1, 0), meaning: "高兴的"),
            record("old", date(31, 23, 59, month: 10), meaning: "快乐的往事"),
        ]
        func texts(_ text: String, _ period: HistoryPeriod) -> [String] {
            HistoryFilter.records(records, matching: text, in: period, now: now, calendar: calendar).map(\.text)
        }
        XCTAssertEqual(texts("", .today), ["happy"])
        XCTAssertEqual(texts("", .week), ["happy", "yesterday", "glad"])
        XCTAssertEqual(texts("", .all).count, 4)
        XCTAssertEqual(texts("快乐", .all), ["happy", "old"])
        XCTAssertEqual(texts("快乐", .week), ["happy"])
        XCTAssertEqual(texts("GLAD", .month), ["glad"])
    }

    func testSelectionSummaryCountsRowsNotShown() {
        XCTAssertEqual(HistoryFilter.selectionSummary(selected: 3, notShown: 0), "已选 3 条")
        XCTAssertEqual(HistoryFilter.selectionSummary(selected: 120, notShown: 90), "已选 120 条（90 条未显示）")
    }

    func testClickTogglesAndShiftClickChecksARange() {
        let order = Array(1...8)
        var selection = ListSelection<Int>()
        selection.toggle(3)
        selection.extend(to: 6, in: order)
        XCTAssertEqual(selection.ids, [3, 4, 5, 6])
        // The anchor stays at 3, so a second Shift-click upwards adds 1–3 and keeps what was checked.
        selection.extend(to: 1, in: order)
        XCTAssertEqual(selection.ids, [1, 2, 3, 4, 5, 6])
        selection.toggle(4)
        XCTAssertEqual(selection.ids, [1, 2, 3, 5, 6])
        // Unchecking 4 moved the anchor there.
        selection.extend(to: 8, in: order)
        XCTAssertEqual(selection.ids, [1, 2, 3, 4, 5, 6, 7, 8])
    }

    func testShiftClickWithoutAnchorActsLikeAClick() {
        var selection = ListSelection<Int>()
        selection.extend(to: 5, in: [1, 2, 3, 4, 5])
        XCTAssertEqual(selection.ids, [5])
        // After select-all there is no anchor either.
        selection.selectAll([1, 2, 3])
        selection.extend(to: 2, in: [1, 2, 3])
        XCTAssertEqual(selection.ids, [1, 3])
        // An anchor that left the list (filter changed, record deleted) is ignored.
        selection.clear()
        selection.toggle(9)
        selection.extend(to: 2, in: [1, 2, 3])
        XCTAssertEqual(selection.ids, [2, 9])
        selection.clear()
        XCTAssertTrue(selection.ids.isEmpty)
    }

    @MainActor
    func testDeletingASetLeavesTheRest() throws {
        let store = RecordStore(inMemory: true)
        let records = ["a", "b", "c"].map { record($0, Date()) }
        records.forEach(store.context.insert)
        store.delete(Array(records.prefix(2)))
        let left = try store.context.fetch(FetchDescriptor<LookupRecord>())
        XCTAssertEqual(left.map(\.text), ["c"])
    }
}
