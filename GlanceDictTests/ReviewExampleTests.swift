import XCTest
@testable import GlanceDict

final class ReviewExampleTests: XCTestCase {
    func testSplitsEnglishFromTranslation() {
        let parts = ReviewText.splitExample("It was pure serendipity that we met. 我们相遇纯属偶然。")
        XCTAssertEqual(parts.source, "It was pure serendipity that we met.")
        XCTAssertEqual(parts.translation, "我们相遇纯属偶然。")
    }

    func testKeepsAnOpeningQuoteWithTheTranslation() {
        let parts = ReviewText.splitExample("\"Fine,\" he said. “好吧，”他说。")
        XCTAssertEqual(parts.source, "\"Fine,\" he said.")
        XCTAssertEqual(parts.translation, "“好吧，”他说。")
    }

    func testEnglishOnlyHasNoTranslation() {
        let parts = ReviewText.splitExample("No translation here.")
        XCTAssertEqual(parts.source, "No translation here.")
        XCTAssertNil(parts.translation)
    }
}

final class ReviewDoneCopyTests: XCTestCase {
    func testNothingGradedSaysNothingIsDue() {
        let copy = ReviewText.doneCopy(gradedThisSession: 0, nextDue: Date().addingTimeInterval(86_400 * 2))
        XCTAssertEqual(copy.title, "暂时没有待复习的词")
        XCTAssertTrue(copy.message?.hasSuffix("到期。") == true)
    }

    func testGradedRoundIsFinished() {
        let copy = ReviewText.doneCopy(gradedThisSession: 3, nextDue: Date().addingTimeInterval(600))
        XCTAssertEqual(copy.title, "本轮复习完成了")
    }

    func testNeverPromisesAReminder() {
        for next in [nil, Date().addingTimeInterval(86_400)] {
            let copy = ReviewText.doneCopy(gradedThisSession: 1, nextDue: next)
            XCTAssertFalse((copy.message ?? "").contains("提醒"))
        }
        XCTAssertNil(ReviewText.doneCopy(gradedThisSession: 1, nextDue: nil).message)
    }

    func testMentionsTheNotificationOnlyWhenRemindersAreOn() {
        let next = Date().addingTimeInterval(86_400)
        XCTAssertTrue(ReviewText.doneCopy(gradedThisSession: 1, nextDue: next, isReminderOn: true).message?.contains("通知") == true)
        XCTAssertFalse(ReviewText.doneCopy(gradedThisSession: 1, nextDue: next, isReminderOn: false).message?.contains("通知") == true)
    }
}
