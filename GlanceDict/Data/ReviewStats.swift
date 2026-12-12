import Foundation

/// The review heatmap's numbers: reviews grouped by local day, and the words behind each day.
enum ReviewStats {
    struct Review {
        let word: String
        let date: Date
    }

    struct Day: Equatable {
        /// Local midnight.
        let start: Date
        /// Each word once, in the order it was first reviewed that day.
        let words: [String]
        var wordCount: Int { words.count }
    }

    static let heatmapWeeks = 12

    /// The first day of the heatmap: the start of the week `weeks - 1` weeks before this one.
    static func heatmapStart(weeks: Int = heatmapWeeks, now: Date, calendar: Calendar = .current) -> Date {
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        return calendar.date(byAdding: .weekOfYear, value: -(weeks - 1), to: thisWeek)!
    }

    /// Every local day from `start` through today, oldest first. Days without reviews have no words;
    /// reviews outside that range are left out.
    static func days(_ reviews: [Review], from start: Date, now: Date, calendar: Calendar = .current) -> [Day] {
        let first = calendar.startOfDay(for: start)
        let today = calendar.startOfDay(for: now)
        var byDay: [Date: [Review]] = [:]
        for review in reviews.sorted(by: { $0.date < $1.date }) {
            byDay[calendar.startOfDay(for: review.date), default: []].append(review)
        }
        var days: [Day] = []
        var day = first
        while day <= today {
            days.append(Day(start: day, words: words(in: byDay[day] ?? [])))
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return days
    }

    /// One day's words, each once ignoring case, in the order first reviewed; the first spelling seen is kept.
    static func words(in reviews: [Review]) -> [String] {
        var seen = Set<String>()
        return reviews.sorted { $0.date < $1.date }.map(\.word).filter { seen.insert($0.lowercased()).inserted }
    }

    /// Different words reviewed across `days`, the window the heatmap shows.
    static func wordCount(in days: [Day]) -> Int {
        Set(days.flatMap { $0.words.map { $0.lowercased() } }).count
    }

    /// Shade of a heatmap cell: 0 for no reviews, then 1–4 for 1–4, 5–9, 10–19 and 20 or more words.
    static func level(wordCount: Int) -> Int {
        switch wordCount {
        case ..<1: return 0
        case 1...4: return 1
        case 5...9: return 2
        case 10...19: return 3
        default: return 4
        }
    }
}
