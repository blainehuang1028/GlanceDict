import SwiftData
import XCTest
@testable import GlanceDict

final class ReviewStatsTests: XCTestCase {
    /// Taipei, weeks starting on Monday, so the tests don't depend on the machine's settings.
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 11) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func review(_ word: String, _ date: Date) -> ReviewStats.Review {
        .init(word: word, date: date)
    }

    func testDaysSplitAtLocalMidnight() {
        // 23:59 and 00:01 Taipei time are different days, though both are 15:59 / 16:01 UTC on Nov 5.
        let now = date(7, 12)
        let reviews = [review("late", date(5, 23, 59)), review("early", date(6, 0, 1))]
        let days = ReviewStats.days(reviews, from: date(5, 0), now: now, calendar: calendar)
        XCTAssertEqual(days.map(\.start), [date(5, 0), date(6, 0), date(7, 0)])
        XCTAssertEqual(days.map { $0.words }, [["late"], ["early"], []])
    }

    func testHeatmapCoversTwelveWholeWeeksEndingToday() {
        let now = date(7, 12) // Saturday 2026-11-07
        let start = ReviewStats.heatmapStart(now: now, calendar: calendar)
        XCTAssertEqual(start, date(17, 0, month: 8)) // Monday, 11 weeks before Monday 2026-11-02
        let reviews = [review("before", start.addingTimeInterval(-1)), review("first", start),
                       review("today", date(7, 23, 59)), review("tomorrow", date(8, 0))]
        let days = ReviewStats.days(reviews, from: start, now: now, calendar: calendar)
        XCTAssertEqual(days.count, 11 * 7 + 6) // the current week runs Monday to Saturday
        XCTAssertEqual(days.first?.words, ["first"])
        XCTAssertEqual(days.last?.words, ["today"])
        XCTAssertEqual(days.flatMap(\.words).count, 2)
    }

    func testWordsAreDedupedInOrder() {
        let words = ReviewStats.words(in: [
            review("Happy", date(7, 9, 10)), review("serendipity", date(7, 9, 0)),
            review("happy", date(7, 9, 20)), review("serendipity", date(7, 9, 12)),
        ])
        XCTAssertEqual(words, ["serendipity", "Happy"])
    }

    func testWordCountCoversTheHeatmapWindowOnly() {
        let now = date(7, 12)
        let start = ReviewStats.heatmapStart(now: now, calendar: calendar)
        let reviews = [review("old", start.addingTimeInterval(-1)), review("a", start),
                       review("A", date(7, 8)), review("b", date(7, 9))]
        let days = ReviewStats.days(reviews, from: start, now: now, calendar: calendar)
        XCTAssertEqual(ReviewStats.wordCount(in: days), 2)
    }

    func testLevels() {
        XCTAssertEqual([0, 1, 4, 5, 9, 10, 19, 20, 80].map { ReviewStats.level(wordCount: $0) }, [0, 1, 1, 2, 2, 3, 3, 4, 4])
    }

    @MainActor
    func testGradeStoresOneReviewWithTheWordAndGrade() throws {
        let store = RecordStore(inMemory: true)
        store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的")
        let item = try XCTUnwrap(store.vocabularyItem(for: "happy"))
        store.grade(item, .forgot)
        store.grade(item, .remembered)
        let events = try store.context.fetch(FetchDescriptor<ReviewEvent>(sortBy: [SortDescriptor(\.date)]))
        XCTAssertEqual(events.map(\.word), ["happy", "happy"])
        XCTAssertEqual(events.map(\.gradeRaw), ["forgot", "remembered"])
        XCTAssertEqual(events.map(\.grade), [.forgot, .remembered])
        // Removing the word keeps its reviews.
        store.removeVocabulary(word: "happy")
        XCTAssertEqual(try store.context.fetchCount(FetchDescriptor<ReviewEvent>()), 2)
    }

    /// A 1.2 store, which has no ReviewEvent, opens with the current schema and has no reviews.
    func testStoreWithoutReviewEventsMigrates() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Old.store")
        do {
            let schema = Schema([LookupRecord.self, VocabularyItem.self])
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            context.insert(VocabularyItem(word: "serendipity", phonetic: "", meaning: ""))
            try context.save()
        }
        let schema = Schema([LookupRecord.self, VocabularyItem.self, ReviewEvent.self])
        let current = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let context = ModelContext(current)
        XCTAssertEqual(try context.fetch(FetchDescriptor<VocabularyItem>()).map(\.word), ["serendipity"])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ReviewEvent>()), 0)
    }
}
