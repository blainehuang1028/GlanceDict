import Foundation
import SwiftData

// CloudKit-backed SwiftData models: every property has a default and nothing is @Attribute(.unique),
// because CloudKit supports neither required values nor uniqueness constraints.

/// One lookup.
@Model
final class LookupRecord {
    var text: String = ""
    var kindRaw: String = QueryKind.word.rawValue
    var languageRaw: String = QueryLanguage.english.rawValue
    var date: Date = Date()
    var phonetic: String = ""
    /// Chinese meaning for an English word, English for a Chinese word, or the sentence translation.
    var meaning: String = ""
    var englishDefinition: String = ""
    var example: String = ""
    /// Inflections and same-root words, e.g. "比较级 happier；n. happiness".
    var forms: String = ""
    /// Private sync metadata, never shown. An old record uploaded to the CloudKit Development
    /// environment needs one real attribute change to become dirty again; bumping this field does
    /// that without touching anything the user wrote (no marker in `meaning` or any other content).
    var cloudTouch: Date = Date.distantPast

    init(text: String, kind: QueryKind, language: QueryLanguage, date: Date = Date()) {
        self.text = text
        self.kindRaw = kind.rawValue
        self.languageRaw = language.rawValue
        self.date = date
    }

    var kind: QueryKind { QueryKind(rawValue: kindRaw) ?? .word }
    var language: QueryLanguage { QueryLanguage(rawValue: languageRaw) ?? .english }
}

/// A word in the vocabulary book, with its spaced-repetition state.
@Model
final class VocabularyItem {
    var word: String = ""
    var phonetic: String = ""
    var meaning: String = ""
    var addedAt: Date = Date()
    var dueAt: Date = Date()
    /// Index into `ReviewSchedule.intervalsDays`; 0 means new or forgotten.
    var step: Int = 0
    var reviewCount: Int = 0
    var lastReviewedAt: Date?
    /// The user's tags, one per line. A string instead of a related entity keeps the CloudKit schema to one field.
    var tagsRaw: String = ""
    /// Private sync metadata, never shown. See `LookupRecord.cloudTouch`.
    var cloudTouch: Date = Date.distantPast

    init(word: String, phonetic: String, meaning: String, now: Date = Date()) {
        self.word = word
        self.phonetic = phonetic
        self.meaning = meaning
        self.addedAt = now
        self.dueAt = now
    }
}

extension VocabularyItem {
    var tags: [String] {
        get { tagsRaw.split(separator: "\n").map(String.init) }
        set { tagsRaw = Self.normalizedTags(newValue).joined(separator: "\n") }
    }

    /// Trimmed, without empties or repeats (case-insensitive), in the order given.
    static func normalizedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// Tags compare case-insensitively, as `normalizedTags` dedupes them.
    static func isSameTag(_ lhs: String, _ rhs: String) -> Bool {
        lhs.caseInsensitiveCompare(rhs) == .orderedSame
    }

    func hasTag(_ tag: String) -> Bool {
        tags.contains { Self.isSameTag($0, tag) }
    }

    /// Every tag in use, sorted for menus.
    static func allTags(in items: [VocabularyItem]) -> [String] {
        normalizedTags(items.flatMap(\.tags)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

extension VocabularyItem {
    enum Status { case due, learning, mastered }

    /// Steps index ReviewSchedule.intervalsDays; from step 4 (15 days by default) a word counts as mastered,
    /// or from the last step when the user's schedule is shorter.
    static var masteredStep: Int { min(4, ReviewSchedule.intervalsDays.count - 1) }

    func status(now: Date = Date()) -> Status {
        if dueAt <= now { return .due }
        return step >= Self.masteredStep ? .mastered : .learning
    }

    /// How many of the three progress bars are filled.
    var level: Int { step >= Self.masteredStep ? 3 : min(step, 3) }
}

/// One graded review, for the review heatmap. Each review inserts its own record instead of bumping a counter,
/// so two Macs reviewing on the same day both keep their reviews after syncing. The word is stored as text, which is
/// the same on every Mac and survives the word being removed from the vocabulary book.
@Model
final class ReviewEvent {
    var word: String = ""
    var date: Date = Date()
    /// The grade's case name ("forgot", "fuzzy", "remembered"), not its Chinese title, so renaming a title
    /// never orphans old records.
    var gradeRaw: String = ""

    init(word: String, date: Date, grade: ReviewSchedule.Grade) {
        self.word = word
        self.date = date
        self.gradeRaw = grade.storedName
    }

    var grade: ReviewSchedule.Grade? { ReviewSchedule.Grade.allCases.first { $0.storedName == gradeRaw } }
}
