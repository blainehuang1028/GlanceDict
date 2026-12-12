import Foundation

/// Runs every source for a query concurrently and merges them into one `LookupResult`.
/// Youdao is the primary source; the system dictionaries and ECDICT fill in, and take over
/// when Youdao fails. Failures are kept in `sourceErrors` so the panel can say so.
final class LookupService {
    private let youdao = YoudaoClient()
    private let system = SystemDictionary.shared
    private let offline: OfflineDictionary?
    let offlineOpenError: String?

    init() {
        do {
            offline = try OfflineDictionary()
            offlineOpenError = nil
        } catch {
            offline = nil
            offlineOpenError = error.localizedDescription
        }
    }

    func offlineEntry(for query: ClassifiedQuery) -> WordEntry? {
        guard query.kind == .word, query.language == .english else { return nil }
        return offline?.entry(for: query.text)
    }

    func suggestions(for prefix: String, limit: Int = 6) -> [OfflineDictionary.Suggestion] {
        offline?.suggestions(prefix: prefix, limit: limit) ?? []
    }

    var offlineEntryCount: Int {
        offline?.entryCount() ?? 0
    }

    func lookUp(_ query: ClassifiedQuery, offlineEntry: WordEntry?) async throws -> LookupResult {
        try Task.checkCancellation()
        var result = LookupResult(query: query)

        do {
            if query.kind == .word {
                async let online = youdao.lookUpWord(query)
                result.systemEntries = systemDictionaryEntries(for: query, errors: &result.sourceErrors)
                result.word = offlineEntry
                if let entry = try await online {
                    result.word = Self.merge(primary: entry, fallback: offlineEntry)
                    result.offlineWord = offlineEntry
                    result.isFromYoudao = true
                }
                try Task.checkCancellation()
            }
            if result.word == nil, result.systemEntries.isEmpty {
                result.translation = try await youdao.translate(query.text)
                result.isFromYoudao = query.kind == .sentence
            }
        } catch {
            try Task.checkCancellation()
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            result.sourceErrors[.youdao] = error.localizedDescription
        }
        try Task.checkCancellation()
        if query.kind == .word, let offlineOpenError { result.sourceErrors[.offline] = offlineOpenError }
        return result
    }

    private func systemDictionaryEntries(for query: ClassifiedQuery,
                                         errors: inout [LookupSource: String]) -> [SystemDictionaryEntry] {
        guard system.isPrivateAPIAvailable else {
            errors[.systemDictionary] = "系统词典接口不可用，以下为纯文本释义"
            return system.plainTextEntry(for: query.text).map { [$0] } ?? []
        }
        guard query.language == .english else { return [] }
        return SystemDictionary.Book.allCases.compactMap { system.entry(for: query.text, in: $0) }
    }

    /// Youdao wins; ECDICT supplies inflections and an English definition Youdao did not return.
    static func merge(primary: WordEntry, fallback: WordEntry?) -> WordEntry {
        guard let fallback else { return primary }
        var merged = primary
        if merged.forms.isEmpty { merged.forms = fallback.forms }
        if merged.englishDefinition == nil { merged.englishDefinition = fallback.englishDefinition }
        if merged.usPhonetic == nil, merged.ukPhonetic == nil { merged.usPhonetic = fallback.usPhonetic }
        // Youdao reports "wend" for "went"; ECDICT's lemma ("go") is what people expect.
        merged.prototype = fallback.prototype ?? merged.prototype
        return merged
    }

}
