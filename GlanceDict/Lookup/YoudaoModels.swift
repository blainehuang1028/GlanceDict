import Foundation

/// The subset of Youdao's web dictionary (jsonversion=4) response GlanceDict uses.
/// Youdao omits whole sections when it has nothing, so everything is optional.
struct YoudaoDictResponse: Decodable {
    let ec: EnglishToChinese?
    let ce: ChineseToEnglish?
    let ee: EnglishToEnglish?
    let relWord: RelatedWords?
    let phrs: Phrases?
    let blngSentsPart: BilingualSentences?

    enum CodingKeys: String, CodingKey {
        case ec, ce, ee, phrs
        case relWord = "rel_word"
        case blngSentsPart = "blng_sents_part"
    }

    struct EnglishToChinese: Decodable {
        struct Word: Decodable {
            struct Translation: Decodable { let pos: String?; let tran: String? }
            struct FormWrapper: Decodable { let wf: Form }
            struct Form: Decodable { let name: String; let value: String }
            let usphone: String?
            let ukphone: String?
            let trs: [Translation]?
            let wfs: [FormWrapper]?
            let prototype: String?
        }
        let word: Word?
    }

    struct ChineseToEnglish: Decodable {
        struct Word: Decodable {
            struct Translation: Decodable {
                let text: String?
                let tran: String?
                enum CodingKeys: String, CodingKey { case text = "#text", tran = "#tran" }
            }
            let phone: String?
            let trs: [Translation]?
        }
        let word: Word?
    }

    struct EnglishToEnglish: Decodable {
        struct Word: Decodable {
            struct Group: Decodable {
                struct Item: Decodable { let tran: String? }
                let pos: String?
                let tr: [Item]?
            }
            let trs: [Group]?
        }
        let word: Word?
    }

    struct RelatedWords: Decodable {
        struct RelWrapper: Decodable { let rel: Rel }
        struct Rel: Decodable {
            struct Word: Decodable { let word: String; let tran: String? }
            let pos: String?
            let words: [Word]?
        }
        let rels: [RelWrapper]?
    }

    struct Phrases: Decodable {
        struct Phrase: Decodable { let headword: String; let translation: String? }
        let phrs: [Phrase]?
    }

    struct BilingualSentences: Decodable {
        struct Pair: Decodable {
            let sentence: String
            let translation: String?
            enum CodingKeys: String, CodingKey { case sentence, translation = "sentence-translation" }
        }
        let pairs: [Pair]?
        enum CodingKeys: String, CodingKey { case pairs = "sentence-pair" }
    }

    func wordEntry(for headword: String) -> WordEntry? {
        var entry = WordEntry(headword: headword)

        if let word = ec?.word {
            entry.usPhonetic = word.usphone.nonEmpty
            entry.ukPhonetic = word.ukphone.nonEmpty
            entry.prototype = word.prototype.nonEmpty
            entry.senses = (word.trs ?? []).compactMap { tr in
                tr.tran.nonEmpty.map { WordEntry.Sense(partOfSpeech: tr.pos.nonEmpty, meaning: $0) }
            }
            entry.forms = (word.wfs ?? []).map { WordEntry.WordForm(name: $0.wf.name, value: $0.wf.value) }
        } else if let word = ce?.word {
            entry.pinyin = word.phone.nonEmpty
            entry.senses = (word.trs ?? []).compactMap { tr in
                guard let english = tr.text.nonEmpty else { return nil }
                let meaning = tr.tran.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "；; ")) }
                return WordEntry.Sense(partOfSpeech: nil, meaning: meaning ?? "", englishWord: english)
            }
        }

        entry.englishDefinition = ee?.word?.trs?.lazy.compactMap { $0.tr?.first?.tran }.first

        entry.relatedGroups = (relWord?.rels ?? []).compactMap { wrapper in
            let words = (wrapper.rel.words ?? []).map { WordEntry.Phrase(text: $0.word, meaning: $0.tran ?? "") }
            guard let pos = wrapper.rel.pos, !words.isEmpty else { return nil }
            return WordEntry.RelatedGroup(partOfSpeech: pos, words: words)
        }

        entry.phrases = (phrs?.phrs ?? []).prefix(6).map {
            WordEntry.Phrase(text: $0.headword, meaning: $0.translation ?? "")
        }

        entry.examples = (blngSentsPart?.pairs ?? []).prefix(3).map {
            WordEntry.Example(source: $0.sentence, translation: $0.translation ?? "")
        }

        return entry.isEmpty ? nil : entry
    }
}

extension Optional where Wrapped == String {
    /// nil for nil, empty or whitespace-only strings.
    var nonEmpty: String? {
        guard let value = self?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
