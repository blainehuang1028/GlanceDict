import Foundation

/// Tab-separated export that Anki's "Import File" reads directly: one note per line after `#` header lines,
/// which Anki 2.1.55+ reads as import settings and older versions skip as comments.
enum TSVExporter {
    struct WordRow: Equatable {
        var word: String
        var phonetic: String
        var meaning: String
        var englishDefinition: String
        var example: String
        var forms: String
        var count: Int
        var lastLookup: Date
        var tags: [String] = []
    }

    static let wordFields = ["单词", "音标", "中文释义", "英英释义", "例句", "词性和派生", "查询次数", "最近查询时间", "标签"]

    /// Groups word lookups by text; each descriptive field comes from the newest lookup that has it
    /// (a failed lookup leaves an empty record).
    static func wordRows(from records: [LookupRecord]) -> [WordRow] {
        let words = records.filter { $0.kind == .word }
        return Dictionary(grouping: words, by: \.text).map { row(text: $0, group: $1) }
            .sorted { ($0.count, $0.lastLookup) > ($1.count, $1.lastLookup) }
    }

    private static func row(text: String, group: [LookupRecord]) -> WordRow {
        let newestFirst = group.sorted { $0.date > $1.date }
        func newest(_ field: KeyPath<LookupRecord, String>) -> String {
            newestFirst.lazy.map { $0[keyPath: field] }.first { !$0.isEmpty } ?? ""
        }
        return WordRow(word: text, phonetic: newest(\.phonetic), meaning: newest(\.meaning),
                       englishDefinition: newest(\.englishDefinition), example: newest(\.example),
                       forms: newest(\.forms), count: group.count, lastLookup: newestFirst[0].date)
    }

    /// Rows for the vocabulary export (TSV, AnkiConnect, flomo): the vocabulary words, narrowed to those carrying any
    /// of `tags` when some are chosen. Lookups that differ only by case count as one word. Fields come from the newest
    /// lookups; an empty phonetic or meaning falls back to the vocabulary item.
    static func vocabularyRows(records: [LookupRecord], vocabulary: [VocabularyItem], tags: Set<String>) -> [WordRow] {
        let lookupsByWord = Dictionary(grouping: records.filter { $0.kind == .word }, by: { $0.text.lowercased() })
            .mapValues { row(text: $0[0].text, group: $0) }
        let chosen = Set(tags.map { $0.lowercased() })
        return vocabulary.filter { item in chosen.isEmpty || item.tags.contains { chosen.contains($0.lowercased()) } }.map { item in
            var row = lookupsByWord[item.word.lowercased()]
                ?? WordRow(word: item.word, phonetic: item.phonetic, meaning: item.meaning, englishDefinition: "",
                           example: "", forms: "", count: 0, lastLookup: item.addedAt)
            row.word = item.word
            if row.phonetic.isEmpty { row.phonetic = item.phonetic }
            if row.meaning.isEmpty { row.meaning = item.meaning }
            row.tags = item.tags
            return row
        }
    }

    static func wordsTSV(_ rows: [WordRow]) -> String {
        let header = "#separator:tab\n#html:true\n#tags column:\(wordFields.count)\n"
        return header + rows.map { row in
            [row.word, row.phonetic, row.meaning, row.englishDefinition, row.example, row.forms,
             String(row.count), timestamp(row.lastLookup), ankiTags(row.tags)].map(clean).joined(separator: "\t")
        }
        .joined(separator: "\n") + "\n"
    }

    /// Anki separates tags with spaces, so spaces inside a tag become underscores.
    static func ankiTags(_ tags: [String]) -> String {
        tags.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: "_") }.joined(separator: " ")
    }

    static let vocabularyCSVFields = ["单词", "音标", "释义", "加入时间", "下次复习", "复习次数"]

    /// The vocabulary as RFC 4180 CSV with a header row, for spreadsheets.
    static func vocabularyCSV(_ items: [VocabularyItem]) -> String {
        let rows = items.map { item in
            [item.word, item.phonetic, item.meaning, timestamp(item.addedAt), timestamp(item.dueAt),
             String(item.reviewCount)]
        }
        return ([vocabularyCSVFields] + rows)
            .map { $0.map(csvField).joined(separator: ",") }
            .joined(separator: "\r\n") + "\r\n"
    }

    /// Spreadsheets run a cell that starts with `=`, `+`, `-` or `@` as a formula. A leading apostrophe
    /// keeps it text while still showing the value; quoting is unchanged for everything else.
    static func csvField(_ field: String) -> String {
        let guarded = field.first.map { "=+-@\t\r".contains($0) } == true ? "'" + field : field
        guard guarded.contains(where: { ",\"\r\n".contains($0) }) else { return guarded }
        return "\"" + guarded.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Escapes markup before line breaks become `<br>`: both the TSV (`#html:true`) and AnkiConnect
    /// notes render fields as HTML, so a dictionary entry containing `<` must not be read as markup.
    static func clean(_ field: String) -> String {
        escapeHTML(field.replacingOccurrences(of: "\t", with: " "))
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
            .replacingOccurrences(of: "\r", with: "<br>")
    }

    static func escapeHTML(_ field: String) -> String {
        field.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
