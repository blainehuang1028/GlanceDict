import SwiftData
import XCTest
@testable import GlanceDict

final class VocabularyTagTests: XCTestCase {
    func testTagsAreTrimmedDedupedAndStoredOnePerLine() {
        let item = VocabularyItem(word: "happy", phonetic: "", meaning: "")
        XCTAssertEqual(item.tags, [])
        item.tags = [" 雅思 ", "", "Reading", "reading", "雅思"]
        XCTAssertEqual(item.tags, ["雅思", "Reading"])
        XCTAssertEqual(item.tagsRaw, "雅思\nReading")
    }

    @MainActor
    func testStoreSavesTags() throws {
        let store = RecordStore(inMemory: true)
        store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的")
        let item = try XCTUnwrap(store.vocabularyItem(for: "happy"))
        store.setTags(["雅思"], for: item)
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.tags, ["雅思"])
    }

    @MainActor
    func testFailedTagChangesKeepSavedTagsAndCanBeRetried() throws {
        var failSave = false
        let store = RecordStore(inMemory: true) { context in
            if failSave { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        }
        store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的")
        store.addVocabulary(word: "went", phonetic: "", meaning: "去过")
        let happy = try XCTUnwrap(store.vocabularyItem(for: "happy"))
        let went = try XCTUnwrap(store.vocabularyItem(for: "went"))
        store.setTags(["阅读"], for: happy)
        store.setTags(["阅读", "旅行"], for: went)

        failSave = true
        XCTAssertFalse(store.setTags(["其他"], for: happy))
        XCTAssertEqual(happy.tags, ["阅读"])
        XCTAssertNil(store.renameTag("阅读", to: "旅行"))
        XCTAssertEqual(happy.tags, ["阅读"])
        XCTAssertEqual(went.tags, ["阅读", "旅行"])
        XCTAssertFalse(store.removeTag("阅读"))
        XCTAssertEqual(happy.tags, ["阅读"])
        XCTAssertEqual(went.tags, ["阅读", "旅行"])
        XCTAssertNotNil(store.saveError)

        failSave = false
        XCTAssertEqual(store.renameTag("阅读", to: "旅行"), "旅行")
        XCTAssertEqual(happy.tags, ["旅行"])
        XCTAssertEqual(went.tags, ["旅行"])
        XCTAssertNil(store.saveError)
    }

    @MainActor
    private func storeWithWords(_ tagsByWord: [String: [String]]) -> RecordStore {
        let store = RecordStore(inMemory: true)
        for (word, tags) in tagsByWord {
            store.addVocabulary(word: word, phonetic: "", meaning: "")
            store.setTags(tags, for: store.vocabularyItem(for: word)!)
        }
        return store
    }

    @MainActor
    func testRenameTagChangesEveryWord() {
        let store = storeWithWords(["happy": ["雅思", "日常"], "ephemeral": ["雅思"], "went": ["日常"]])
        XCTAssertEqual(store.renameTag("雅思", to: "  IELTS "), "IELTS")
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.tags, ["IELTS", "日常"])
        XCTAssertEqual(store.vocabularyItem(for: "ephemeral")?.tags, ["IELTS"])
        XCTAssertEqual(store.vocabularyItem(for: "went")?.tags, ["日常"])
    }

    /// Renaming onto an existing tag merges them, one copy per word, in the new spelling.
    @MainActor
    func testRenameTagOntoExistingTagMergesWithoutRepeats() {
        let store = storeWithWords(["happy": ["雅思", "reading"], "ephemeral": ["雅思"], "went": ["reading"]])
        store.renameTag("雅思", to: "Reading")
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.tags, ["Reading"])
        XCTAssertEqual(store.vocabularyItem(for: "ephemeral")?.tags, ["Reading"])
        XCTAssertEqual(store.vocabularyItem(for: "went")?.tags, ["Reading"])
        let all = (try? store.context.fetch(FetchDescriptor<VocabularyItem>())) ?? []
        XCTAssertEqual(VocabularyItem.allTags(in: all), ["Reading"])
    }

    @MainActor
    func testRenameTagRejectsBlankName() {
        let store = storeWithWords(["happy": ["雅思"]])
        XCTAssertNil(store.renameTag("雅思", to: " \n "))
        XCTAssertNil(store.renameTag("雅思", to: ""))
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.tags, ["雅思"])
    }

    @MainActor
    func testRemoveTagKeepsTheWords() {
        let store = storeWithWords(["happy": ["雅思", "日常"], "ephemeral": ["雅思"]])
        store.removeTag("雅思")
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.tags, ["日常"])
        XCTAssertEqual(store.vocabularyItem(for: "ephemeral")?.tags, [])
    }

    /// The vocabulary page exports its own words, not every looked-up word.
    func testVocabularyRowsWithoutTagsTakeEveryVocabularyWordOnly() {
        let happyLookups = [LookupRecord(text: "happy", kind: .word, language: .english),
                            LookupRecord(text: "happy", kind: .word, language: .english)]
        happyLookups[1].meaning = "adj. 快乐的（最新）"
        happyLookups[1].date = happyLookups[0].date.addingTimeInterval(60)
        let records = happyLookups + [LookupRecord(text: "went", kind: .word, language: .english)]
        let happy = VocabularyItem(word: "Happy", phonetic: "", meaning: "")
        happy.tags = ["雅思"]
        let ephemeral = VocabularyItem(word: "ephemeral", phonetic: "ɪˈfemərəl", meaning: "adj. 短暂的")

        let rows = TSVExporter.vocabularyRows(records: records, vocabulary: [happy, ephemeral], tags: [])
        XCTAssertEqual(rows.map(\.word), ["Happy", "ephemeral"])
        XCTAssertEqual(rows[0].meaning, "adj. 快乐的（最新）")
        XCTAssertEqual(rows[0].count, 2)
        XCTAssertEqual(rows[0].tags, ["雅思"])
        XCTAssertEqual(rows[1].meaning, "adj. 短暂的")
        XCTAssertEqual(rows[1].tags, [])
    }

    func testVocabularyRowsWithTagsTakeTaggedWordsAndFallBackWithoutLookups() {
        let record = LookupRecord(text: "happy", kind: .word, language: .english)
        record.example = "I'm happy. 我很高兴。"
        let happy = VocabularyItem(word: "happy", phonetic: "ˈhæpi", meaning: "adj. 快乐的")
        happy.tags = ["雅思", "日常"]
        let ephemeral = VocabularyItem(word: "ephemeral", phonetic: "ɪˈfemərəl", meaning: "adj. 短暂的")
        ephemeral.tags = ["雅思"]
        let untagged = VocabularyItem(word: "went", phonetic: "", meaning: "")

        let rows = TSVExporter.vocabularyRows(records: [record], vocabulary: [happy, ephemeral, untagged], tags: ["雅思"])
        XCTAssertEqual(rows.map(\.word), ["happy", "ephemeral"])
        XCTAssertEqual(rows[0].example, "I'm happy. 我很高兴。")
        XCTAssertEqual(rows[1].meaning, "adj. 短暂的")
        XCTAssertEqual(rows[1].count, 0)
        XCTAssertEqual(TSVExporter.vocabularyRows(records: [record], vocabulary: [happy, ephemeral], tags: ["日常"]).map(\.word), ["happy"])
    }

    func testTSVHeaderPointsAnkiAtTheTagsColumn() {
        var row = TSVExporter.WordRow(word: "happy", phonetic: "", meaning: "快乐的", englishDefinition: "", example: "",
                                      forms: "", count: 1, lastLookup: Date(timeIntervalSince1970: 0))
        row.tags = ["雅思", "phrasal verb"]
        let lines = TSVExporter.wordsTSV([row]).split(separator: "\n")
        XCTAssertEqual(lines.prefix(3), ["#separator:tab", "#html:true", "#tags column:9"])
        let columns = lines[3].split(separator: "\t", omittingEmptySubsequences: false)
        XCTAssertEqual(columns.count, 9)
        XCTAssertEqual(columns[8], "雅思 phrasal_verb")
    }

    /// A store written before tags existed opens with the current model, and old words get no tags.
    func testStoreWithoutTagsMigrates() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Old.store")

        do {
            let schema = Schema(versionedSchema: SchemaV1_1.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            context.insert(SchemaV1_1.VocabularyItem(word: "serendipity"))
            try context.save()
        }

        let schema = Schema([LookupRecord.self, VocabularyItem.self])
        let current = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let items = try ModelContext(current).fetch(FetchDescriptor<VocabularyItem>())
        XCTAssertEqual(items.map(\.word), ["serendipity"])
        XCTAssertEqual(items.first?.tags, [])
    }
}

/// The 1.1 models, field for field, to write a pre-tags store.
enum SchemaV1_1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 1, 0)
    static var models: [any PersistentModel.Type] { [LookupRecord.self, VocabularyItem.self] }

    @Model
    final class LookupRecord {
        var text: String = ""
        var kindRaw: String = "word"
        var languageRaw: String = "english"
        var date: Date = Date()
        var phonetic: String = ""
        var meaning: String = ""
        var englishDefinition: String = ""
        var example: String = ""
        var forms: String = ""
        init() {}
    }

    @Model
    final class VocabularyItem {
        var word: String = ""
        var phonetic: String = ""
        var meaning: String = ""
        var addedAt: Date = Date()
        var dueAt: Date = Date()
        var step: Int = 0
        var reviewCount: Int = 0
        var lastReviewedAt: Date?
        init(word: String) { self.word = word }
    }
}
