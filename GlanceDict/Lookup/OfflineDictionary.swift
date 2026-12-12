import Foundation
import SQLite3

/// Bundled, trimmed ECDICT (see tools/build_ecdict.py). English → Chinese only.
final class OfflineDictionary {
    enum OpenError: LocalizedError {
        case missingResource
        case sqlite(String)

        var errorDescription: String? {
            switch self {
            case .missingResource: return "应用包里缺少 ecdict.sqlite"
            case .sqlite(let message): return "离线词典打开失败：\(message)"
            }
        }
    }

    struct Suggestion: Hashable, Identifiable {
        let word: String
        let meaning: String
        var id: String { word }
    }

    private let db: OpaquePointer
    private let queue = DispatchQueue(label: "com.blaine.glancedict.ecdict")

    static func bundledURL(in bundle: Bundle = .main) -> URL? {
        if let direct = bundle.url(forResource: "ecdict", withExtension: "sqlite") {
            return direct
        }
        // App extensions (e.g. Share Extension under PlugIns/) share the parent app's bundled resource.
        let parentApp = bundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        if let parentBundle = Bundle(url: parentApp),
           let shared = parentBundle.url(forResource: "ecdict", withExtension: "sqlite") {
            return shared
        }
        return nil
    }

    convenience init(bundle: Bundle = .main) throws {
        guard let url = Self.bundledURL(in: bundle) else {
            throw OpenError.missingResource
        }
        try self.init(url: url)
    }

    init(url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            sqlite3_close(handle)
            throw OpenError.sqlite(message)
        }
        db = handle
    }

    deinit { sqlite3_close(db) }

    func entry(for word: String) -> WordEntry? {
        queue.sync {
            var statement: OpaquePointer?
            let sql = "SELECT word, phonetic, translation, definition, exchange FROM entries WHERE word = ? COLLATE NOCASE LIMIT 1"
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
            defer { sqlite3_finalize(statement) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            sqlite3_bind_text(statement, 1, word, -1, transient)
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }

            func column(_ index: Int32) -> String? {
                // Some ECDICT rows store line breaks as the two characters "\\n" instead of a real newline.
                sqlite3_column_text(statement, index).map { String(cString: $0).replacingOccurrences(of: "\\n", with: "\n") }
            }
            var entry = WordEntry(headword: column(0) ?? word)
            entry.usPhonetic = column(1).nonEmpty
            entry.senses = Self.senses(from: column(2) ?? "")
            entry.englishDefinition = column(3).nonEmpty?.components(separatedBy: "\n").first.map(Self.withoutLeadingPartOfSpeech)
            (entry.forms, entry.prototype) = Self.forms(from: column(4) ?? "")
            return entry
        }
    }

    /// "adj. 快乐的\n[网络] 快乐" → senses split by line, part of speech peeled off the front.
    static func senses(from translation: String) -> [WordEntry.Sense] {
        translation.components(separatedBy: "\n").compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            if let match = trimmed.firstMatch(of: #/^([a-z]+\.)\s*(.+)$/#) {
                return WordEntry.Sense(partOfSpeech: String(match.1), meaning: String(match.2))
            }
            return WordEntry.Sense(partOfSpeech: nil, meaning: trimmed)
        }
    }

    /// WordNet glosses start with a bare part-of-speech letter ("n a loose gown"); drop it.
    static func withoutLeadingPartOfSpeech(_ line: String) -> String {
        guard let match = line.firstMatch(of: #/^(?:n|v|a|s|r|adj|adv|vt|vi)\s+(.+)$/#) else { return line }
        return String(match.1)
    }

    /// ECDICT exchange codes, e.g. "p:went/d:gone/i:going/3:goes/0:go".
    static func forms(from exchange: String) -> ([WordEntry.WordForm], String?) {
        let names = ["p": "过去式", "d": "过去分词", "i": "现在分词", "3": "第三人称单数",
                     "r": "比较级", "t": "最高级", "s": "复数"]
        var forms: [WordEntry.WordForm] = []
        var lemma: String?
        for item in exchange.split(separator: "/") {
            let parts = item.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            if parts[0] == "0" { lemma = parts[1] }
            if let name = names[parts[0]] { forms.append(.init(name: name, value: parts[1])) }
        }
        return (forms, lemma)
    }

    func entryCount() -> Int {
        queue.sync {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM entries", -1, &statement, nil) == SQLITE_OK else { return 0 }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    /// Fast prefix suggestions using the `COLLATE NOCASE` primary key index.
    func suggestions(prefix: String, limit: Int = 6) -> [Suggestion] {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, limit > 0,
              trimmed.unicodeScalars.allSatisfy({
                  ($0.value >= 97 && $0.value <= 122)
                      || ($0.value >= 65 && $0.value <= 90)
                      || $0 == "'" || $0 == "-"
              })
        else { return [] }

        let lower = trimmed.lowercased()
        var scalars = Array(lower.unicodeScalars)
        guard let last = scalars.popLast(), let next = UnicodeScalar(last.value + 1) else { return [] }
        scalars.append(next)
        let upper = String(String.UnicodeScalarView(scalars))

        return queue.sync {
            var statement: OpaquePointer?
            let sql = "SELECT word, translation FROM entries WHERE word >= ? AND word < ? ORDER BY length(word), word LIMIT ?"
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
            defer { sqlite3_finalize(statement) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            sqlite3_bind_text(statement, 1, lower, -1, transient)
            sqlite3_bind_text(statement, 2, upper, -1, transient)
            sqlite3_bind_int(statement, 3, Int32(limit))

            var results: [Suggestion] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let wordPtr = sqlite3_column_text(statement, 0) else { continue }
                let word = String(cString: wordPtr)
                let rawTranslation = sqlite3_column_text(statement, 1).map {
                    String(cString: $0).replacingOccurrences(of: "\\n", with: "\n")
                } ?? ""
                let lines = rawTranslation.components(separatedBy: "\n")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let preferredLine = lines.first { !$0.hasPrefix("[网络]") } ?? lines.first ?? ""
                results.append(Suggestion(word: word, meaning: preferredLine))
            }
            return results
        }
    }
}
