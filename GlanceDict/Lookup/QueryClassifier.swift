import Foundation

enum QueryKind: String, Codable, CaseIterable {
    case word
    case sentence
}

enum QueryLanguage: String, Codable {
    case english
    case chinese
}

struct ClassifiedQuery: Hashable {
    let text: String
    let kind: QueryKind
    let language: QueryLanguage
}

/// Decides whether a piece of text is looked up in dictionaries or translated.
/// English: at most `maxEnglishWords` words and no punctuation → word.
/// Chinese: at most `maxChineseCharacters` characters and no punctuation → word.
struct QueryClassifier {
    var maxEnglishWords = 3
    var maxChineseCharacters = 4

    private static let punctuation = CharacterSet(charactersIn: ".!?,;:。！？，；：、\"“”()（）")

    func classify(_ rawText: String) -> ClassifiedQuery? {
        let text = Self.normalize(rawText)
        guard !text.isEmpty else { return nil }

        let language: QueryLanguage = text.unicodeScalars.contains(where: Self.isHan) ? .chinese : .english
        let hasPunctuation = text.unicodeScalars.contains(where: Self.punctuation.contains)

        let isWord: Bool
        switch language {
        case .english:
            let wordCount = text.split(whereSeparator: \.isWhitespace).count
            isWord = wordCount <= maxEnglishWords && !hasPunctuation
        case .chinese:
            isWord = text.count <= maxChineseCharacters && !hasPunctuation && !text.contains(" ")
        }
        return ClassifiedQuery(text: text, kind: isWord ? .word : .sentence, language: language)
    }

    /// Marks a selection drags along around a single word: quotes, brackets, dashes, ellipses and sentence punctuation.
    private static let wrappingMarks = punctuation.union(CharacterSet(charactersIn: "'‘’「」『』《》【】[]—–…·"))

    /// Collapses whitespace and line breaks (text copied from PDFs often has hard wraps). When what is left is one word
    /// wrapped in punctuation ("serendipity," or 「机缘」), the punctuation goes so the word is looked up; a sentence stays as it is.
    static func normalize(_ text: String) -> String {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var scalars = Substring(collapsed).unicodeScalars
        while let first = scalars.first, wrappingMarks.contains(first) { scalars.removeFirst() }
        while let last = scalars.last, wrappingMarks.contains(last) { scalars.removeLast() }
        let core = String(scalars)
        let isOneWord = !core.unicodeScalars.contains { $0 == " " || punctuation.contains($0) }
        return isOneWord ? core : collapsed
    }

    static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0x20000...0x2A6DF, 0xF900...0xFAFF: return true
        default: return false
        }
    }
}
