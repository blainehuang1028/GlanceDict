#if DEBUG
import Foundation

/// `open GlanceDict.app --args -sampleData YES` runs on an in-memory store filled with these words, so screens
/// can be checked (and shot for social posts) without touching the real GlanceDict.store, which syncs.
/// Twelve tagged words, three weeks of lookups including sentences, and twelve weeks of review events.
enum DebugSampleData {
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "sampleData") }

    private struct Word {
        let word, phonetic, meaning: String
        let tags: [String]
        let addedDaysAgo: Double
        let dueInDays: Double
        let step: Int
        var example = ""
    }

    private static let words: [Word] = [
        Word(word: "glance", phonetic: "ɡlæns", meaning: "v. 瞥一眼，扫视；n. 一瞥", tags: ["阅读"],
             addedDaysAgo: 20, dueInDays: -1, step: 1,
             example: "She took a quick glance at the menu. 她匆匆看了一眼菜单。"),
        Word(word: "meticulous", phonetic: "məˈtɪkjələs", meaning: "adj. 一丝不苟的；极其仔细的", tags: ["雅思"],
             addedDaysAgo: 18, dueInDays: -1, step: 1,
             example: "She kept meticulous notes of every experiment. 她把每次实验都记得一丝不苟。"),
        Word(word: "ephemeral", phonetic: "ɪˈfemərəl", meaning: "adj. 短暂的；转瞬即逝的", tags: ["阅读", "雅思"],
             addedDaysAgo: 15, dueInDays: 0, step: 2),
        Word(word: "ubiquitous", phonetic: "juːˈbɪkwɪtəs", meaning: "adj. 无所不在的；普遍存在的", tags: ["雅思"],
             addedDaysAgo: 80, dueInDays: 20, step: 5),
        Word(word: "wrapper", phonetic: "ˈræpər", meaning: "n. 包装纸，包装材料；（书的）护封", tags: ["阅读"],
             addedDaysAgo: 3, dueInDays: 1, step: 0),
        Word(word: "nuance", phonetic: "ˈnuːɑːns", meaning: "n. 细微差别", tags: ["阅读"],
             addedDaysAgo: 9, dueInDays: 3, step: 2),
        Word(word: "resilient", phonetic: "rɪˈzɪliənt", meaning: "adj. 有弹性的；能迅速恢复的", tags: ["雅思"],
             addedDaysAgo: 70, dueInDays: 9, step: 4),
        Word(word: "ambiguous", phonetic: "æmˈbɪɡjuəs", meaning: "adj. 模棱两可的；含糊不清的", tags: ["雅思"],
             addedDaysAgo: 60, dueInDays: 5, step: 3),
        Word(word: "linger", phonetic: "ˈlɪŋɡər", meaning: "v. 逗留，徘徊；继续存留", tags: ["阅读"],
             addedDaysAgo: 6, dueInDays: 2, step: 1),
        Word(word: "pragmatic", phonetic: "præɡˈmætɪk", meaning: "adj. 务实的；实用主义的", tags: [],
             addedDaysAgo: 12, dueInDays: 4, step: 2),
        Word(word: "solitude", phonetic: "ˈsɑːlətuːd", meaning: "n. 独处；孤独", tags: ["阅读"],
             addedDaysAgo: 84, dueInDays: 30, step: 5),
        Word(word: "candid", phonetic: "ˈkændɪd", meaning: "adj. 坦率的，直言的", tags: [],
             addedDaysAgo: 2, dueInDays: 1, step: 0),
    ]

    private static let sentences: [(String, String, Double)] = [
        ("The light lingered on the water long after sunset.", "日落之后很久，光还停留在水面上。", 1.2),
        ("Good design is as little design as possible.", "好的设计是尽可能少的设计。", 4.5),
        ("She read the letter twice before she understood it.", "她把信读了两遍才看懂。", 9.3),
    ]

    @MainActor
    static func fill(_ store: RecordStore) {
        let now = Date()
        let day: TimeInterval = 86_400
        let calendar = Calendar.current

        let allDueFuture = UserDefaults.standard.bool(forKey: "shotReviewDone")
        for w in words {
            let item = VocabularyItem(word: w.word, phonetic: w.phonetic, meaning: w.meaning,
                                      now: now.addingTimeInterval(-w.addedDaysAgo * day))
            item.dueAt = now.addingTimeInterval((allDueFuture ? max(1, w.dueInDays) : w.dueInDays) * day)
            item.step = w.step
            item.tags = w.tags
            store.context.insert(item)
        }

        // Lookups over the last three weeks: one to four a day, vocabulary words mixed with words never saved.
        let looseWords: [(String, String, String)] = [
            ("subtle", "ˈsʌtl", "adj. 微妙的；不易察觉的"), ("vivid", "ˈvɪvɪd", "adj. 生动的；鲜艳的"),
            ("wander", "ˈwɑːndər", "v. 漫游，闲逛；走神"), ("curious", "ˈkjʊriəs", "adj. 好奇的；奇特的"),
            ("serene", "səˈriːn", "adj. 平静的，安详的"), ("whimsical", "ˈwɪmzɪkl", "adj. 异想天开的；古怪的"),
        ]
        let lookupWords = words.map { ($0.word, $0.phonetic, $0.meaning, $0.example) } + looseWords.map { ($0.0, $0.1, $0.2, "") }
        for daysAgo in 0..<21 {
            guard let dayStart = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now)) else { continue }
            for k in 0..<[2, 3, 1, 2, 4, 1, 3][daysAgo % 7] {
                let date = dayStart.addingTimeInterval(Double((9 + k * 3 + daysAgo % 4) * 3_600 + (daysAgo * 13 + k * 29) % 60 * 60))
                guard date < now else { continue }
                let (word, phonetic, meaning, example) = lookupWords[(daysAgo * 5 + k * 7) % lookupWords.count]
                let record = LookupRecord(text: word, kind: .word, language: .english, date: date)
                record.phonetic = phonetic
                record.meaning = meaning
                record.example = example
                store.context.insert(record)
            }
        }
        for (text, translation, daysAgo) in sentences {
            let record = LookupRecord(text: text, kind: .sentence, language: .english, date: now.addingTimeInterval(-daysAgo * day))
            record.meaning = translation
            store.context.insert(record)
        }

        // Twelve weeks of reviews: a few words on some days, many rest days, only words already in the vocabulary.
        let grades = ReviewSchedule.Grade.allCases
        for daysAgo in 0..<84 {
            let count = [0, 2, 3, 1, 0, 0, 4, 1, 2, 0, 0, 5, 1][(daysAgo * 7 + daysAgo / 5) % 13]
            let added = words.filter { $0.addedDaysAgo >= Double(daysAgo) }
            guard count > 0, !added.isEmpty,
                  let dayStart = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: now)) else { continue }
            for n in 0..<min(count, added.count) {
                let date = dayStart.addingTimeInterval(Double(9 * 3_600 + n * 240))
                guard date < now else { continue }
                let event = ReviewEvent(word: added[(daysAgo + n * 5) % added.count].word, date: date,
                                        grade: grades[(daysAgo + n) % grades.count])
                store.context.insert(event)
            }
        }
        try! store.context.save()
    }
}
#endif
