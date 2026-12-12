import Foundation

/// Wording used on the review card.
enum ReviewText {
    /// Lookup records keep an example as "English 中文" in one string; the translation starts at the first Han
    /// character, together with any opening quote or bracket written right before it.
    static func splitExample(_ example: String) -> (source: String, translation: String?) {
        let isHan: (Character) -> Bool = { $0.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) } }
        guard var start = example.firstIndex(where: isHan) else { return (example, nil) }
        while start > example.startIndex, !example[example.index(before: start)].isWhitespace {
            start = example.index(before: start)
        }
        let source = example[..<start].trimmingCharacters(in: .whitespaces)
        let translation = example[start...].trimmingCharacters(in: .whitespaces)
        return source.isEmpty ? (example, nil) : (source, translation)
    }

    /// The done state says what actually happened: a finished round only after grading in this visit, and when the
    /// next word comes due. It mentions a notification only when 复习提醒 is on.
    static func doneCopy(gradedThisSession: Int, nextDue: Date?, isReminderOn: Bool = false) -> (title: String, message: String?) {
        let title = gradedThisSession > 0 ? "本轮复习完成了" : "暂时没有待复习的词"
        guard let nextDue else { return (title, nil) }
        let due = "下一个词\(nextDue.formatted(.relative(presentation: .named)))到期"
        return (title, isReminderOn ? due + "，到时会在提醒时间通知你。" : due + "。")
    }

    static func title(of grade: ReviewSchedule.Grade) -> String {
        switch grade {
        case .forgot: return "忘记了"
        case .fuzzy: return "有点模糊"
        case .remembered: return "记住了"
        }
    }

    /// When the word comes back after this grade, read from the schedule itself.
    static func nextReview(step: Int, grade: ReviewSchedule.Grade, now: Date = Date()) -> String {
        let seconds = ReviewSchedule.next(step: step, grade: grade, now: now).dueAt.timeIntervalSince(now)
        if seconds < 3600 { return "\(Int((seconds / 60).rounded())) 分钟后" }
        let days = Int((seconds / 86_400).rounded())
        return days == 1 ? "明天" : "\(days) 天后"
    }
}
