import Foundation

/// Everything the result panel shows for one query. Each source fills its own part;
/// a source that failed records why in `sourceErrors` instead of leaving a silent gap.
struct LookupResult {
    let query: ClassifiedQuery

    var word: WordEntry?
    var translation: SentenceTranslation?
    var systemEntries: [SystemDictionaryEntry] = []
    /// The bundled ECDICT entry as its own selectable source; nil when ECDICT is already the main entry.
    var offlineWord: WordEntry?
    var sourceErrors: [LookupSource: String] = [:]
    var isFromYoudao = false

    var meaning: String {
        let senses = word?.senses.lazy
            .filter { !$0.meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(3).map(\.formatted).joined(separator: "；") ?? ""
        if !senses.isEmpty { return senses }
        return translation?.translated.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var phonetic: String { word?.usPhonetic ?? word?.ukPhonetic ?? word?.pinyin ?? "" }

    var isEmpty: Bool {
        (word?.isEmpty ?? true) && translation == nil && systemEntries.isEmpty
    }
}

enum LookupSource: String, CaseIterable, Identifiable {
    case youdao = "有道"
    case systemDictionary = "系统词典"
    case offline = "离线词典"

    var id: String { rawValue }
}

struct WordEntry: Codable {
    var headword: String
    var usPhonetic: String?
    var ukPhonetic: String?
    /// Chinese pinyin when the query is Chinese.
    var pinyin: String?
    var senses: [Sense] = []
    /// Inflections such as 过去式 → went.
    var forms: [WordForm] = []
    /// Same-root words grouped by part of speech.
    var relatedGroups: [RelatedGroup] = []
    var phrases: [Phrase] = []
    var examples: [Example] = []
    /// First WordNet sense from Youdao or the ECDICT English definition.
    var englishDefinition: String?
    /// The lemma Youdao reports, e.g. "go" for "went".
    var prototype: String?

    var isEmpty: Bool { senses.isEmpty && phrases.isEmpty }

    struct Sense: Hashable, Codable {
        var partOfSpeech: String?
        var meaning: String
        /// For Chinese → English: the English word this sense translates to, shown as a link.
        var englishWord: String?

        var formatted: String {
            [partOfSpeech, englishWord, meaning].compactMap { $0 }.joined(separator: " ")
        }
    }

    struct WordForm: Hashable, Codable {
        var name: String
        var value: String
    }

    struct RelatedGroup: Hashable, Codable {
        var partOfSpeech: String
        var words: [Phrase]
    }

    struct Phrase: Hashable, Codable {
        var text: String
        var meaning: String
    }

    struct Example: Hashable, Codable {
        var source: String
        var translation: String
    }
}

struct SentenceTranslation {
    var source: String
    var translated: String
}

struct SystemDictionaryEntry: Identifiable {
    var id: String { dictionaryName }
    var dictionaryName: String
    /// Full XHTML from the dictionary bundle, or nil when only plain text is available.
    var html: String?
    var styleSheetURL: URL?
    var plainText: String?
}
