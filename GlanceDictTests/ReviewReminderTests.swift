import XCTest
@testable import GlanceDict

final class ReviewReminderTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private func next(_ now: Date, _ due: [Date]) -> (date: Date, dueCount: Int)? {
        ReviewReminder.next(after: now, minuteOfDay: 9 * 60, dueDates: due, calendar: calendar)
    }

    func testTodayWhenTheTimeIsStillAhead() {
        let result = next(date(7, 8), [date(6, 10), date(7, 8, 30), date(7, 12)])
        XCTAssertEqual(result?.date, date(7, 9))
        XCTAssertEqual(result?.dueCount, 2)
    }

    func testTomorrowOnceTodaysTimeHasPassed() {
        let result = next(date(7, 9, 1), [date(6, 10)])
        XCTAssertEqual(result?.date, date(8, 9))
        XCTAssertEqual(result?.dueCount, 1)
    }

    func testSkipsDaysWithNothingDue() {
        // Nothing is due until the 10th at 14:00, so the first reminder is the 11th at 9:00.
        let result = next(date(7, 8), [date(10, 14), date(20, 9)])
        XCTAssertEqual(result?.date, date(11, 9))
        XCTAssertEqual(result?.dueCount, 1)
    }

    func testWordDueExactlyAtTheReminderTimeCounts() {
        let result = next(date(7, 8), [date(9, 9)])
        XCTAssertEqual(result?.date, date(9, 9))
        XCTAssertEqual(result?.dueCount, 1)
    }

    func testNoWordsNoReminder() {
        XCTAssertNil(next(date(7, 8), []))
    }
}
