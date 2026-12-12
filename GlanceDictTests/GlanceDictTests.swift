import AppKit
import SwiftData
import XCTest
@testable import GlanceDict

final class QueryClassifierTests: XCTestCase {
    let classifier = QueryClassifier()

    func testEnglishWordsAndPhrases() {
        XCTAssertEqual(classifier.classify("happy")?.kind, .word)
        XCTAssertEqual(classifier.classify("  look up \n")?.text, "look up")
        XCTAssertEqual(classifier.classify("take care of")?.kind, .word)
        XCTAssertEqual(classifier.classify("don't")?.kind, .word)
    }

    func testEnglishSentences() {
        XCTAssertEqual(classifier.classify("take care of it")?.kind, .sentence)
        XCTAssertEqual(classifier.classify("Hello, world.")?.kind, .sentence)
    }

    func testSurroundingPunctuationFromASelection() {
        for (selection, word) in [("serendipity,", "serendipity"), ("serendipity.", "serendipity"), ("“serendipity”", "serendipity"),
                                  ("‘linger’", "linger"), ("[linger]", "linger"), ("—linger…", "linger"), ("「机缘」", "机缘"),
                                  ("《三体》", "三体"), ("你好，", "你好"), ("don't", "don't")] {
            XCTAssertEqual(classifier.classify(selection)?.text, word, selection)
            XCTAssertEqual(classifier.classify(selection)?.kind, .word, selection)
        }
        XCTAssertEqual(classifier.classify(#""Hello," she said."#)?.text, #""Hello," she said."#)
        XCTAssertEqual(classifier.classify(#"He said "go""#)?.text, #"He said "go""#)
        XCTAssertNil(classifier.classify("“”"))
    }

    func testChinese() {
        XCTAssertEqual(classifier.classify("美丽")?.language, .chinese)
        XCTAssertEqual(classifier.classify("美丽")?.kind, .word)
        XCTAssertEqual(classifier.classify("一举两得")?.kind, .word)
        XCTAssertEqual(classifier.classify("今天天气很好")?.kind, .sentence)
        XCTAssertEqual(classifier.classify("你好，世界")?.kind, .sentence)
    }

    func testEmptyAndThresholds() {
        XCTAssertNil(classifier.classify("   \n"))
        let strict = QueryClassifier(maxEnglishWords: 1, maxChineseCharacters: 2)
        XCTAssertEqual(strict.classify("look up")?.kind, .sentence)
        XCTAssertEqual(strict.classify("美丽的")?.kind, .sentence)
    }
}

final class ReviewScheduleTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)

    func testCustomIntervalsRejectInvalidInputAndClampLegacySteps() {
        XCTAssertEqual(ReviewSchedule.parseIntervals("1, 2, 4, 7, 15, 30"), [1, 2, 4, 7, 15, 30])
        for text in ["", "1", "1,1", "2,1", "0,2", "1,366", "1,,2", "1,x"] {
            XCTAssertNil(ReviewSchedule.parseIntervals(text))
        }
        let next = ReviewSchedule.next(step: 7, grade: .remembered, now: now, intervals: [1, 3])
        XCTAssertEqual(next.step, 1)
        XCTAssertEqual(next.dueAt, now.addingTimeInterval(3 * 86_400))
    }

    func testRememberedMovesUp() {
        let next = ReviewSchedule.next(step: 0, grade: .remembered, now: now, intervals: ReviewSchedule.defaultIntervalsDays)
        XCTAssertEqual(next.step, 1)
        XCTAssertEqual(next.dueAt, now.addingTimeInterval(86_400))
        let later = ReviewSchedule.next(step: 3, grade: .remembered, now: now, intervals: ReviewSchedule.defaultIntervalsDays)
        XCTAssertEqual(later.dueAt, now.addingTimeInterval(7 * 86_400))
    }

    func testForgotResets() {
        let next = ReviewSchedule.next(step: 5, grade: .forgot, now: now)
        XCTAssertEqual(next.step, 0)
        XCTAssertEqual(next.dueAt, now.addingTimeInterval(600))
    }

    func testTopBoxStays() {
        let top = ReviewSchedule.intervalsDays.count - 1
        XCTAssertEqual(ReviewSchedule.next(step: top, grade: .remembered, now: now).step, top)
    }
}

final class OfflineDictionaryTests: XCTestCase {
    func testExchangeParsing() {
        let (forms, lemma) = OfflineDictionary.forms(from: "p:went/d:gone/i:going/3:goes/0:go")
        XCTAssertEqual(forms.map(\.value), ["went", "gone", "going", "goes"])
        XCTAssertEqual(lemma, "go")
    }

    func testSenseParsing() {
        let senses = OfflineDictionary.senses(from: "adj. 快乐的；幸福的\n[网络] 快乐")
        XCTAssertEqual(senses.first, WordEntry.Sense(partOfSpeech: "adj.", meaning: "快乐的；幸福的"))
        XCTAssertNil(senses.last?.partOfSpeech)
    }

    func testBundledDatabase() throws {
        let dictionary = try OfflineDictionary(bundle: Bundle(for: RecordStore.self))
        let went = try XCTUnwrap(dictionary.entry(for: "went"))
        XCTAssertFalse(went.senses.isEmpty)
        XCTAssertEqual(dictionary.entry(for: "Happy")?.headword.lowercased(), "happy")
        XCTAssertNil(dictionary.entry(for: "qwzxqwzx"))
        // Rows that store "\\n" as two characters must still split into lines.
        let wrapper = try XCTUnwrap(dictionary.entry(for: "wrapper"))
        XCTAssertFalse(wrapper.senses.contains { $0.meaning.contains("\\n") })
        XCTAssertFalse(wrapper.englishDefinition?.contains("\\n") ?? false)
        XCTAssertTrue(wrapper.englishDefinition?.hasPrefix("a loose dressing gown") ?? false)
    }
}

@MainActor
final class RecordStoreTests: XCTestCase {
    private func result(_ text: String) -> LookupResult {
        var result = LookupResult(query: QueryClassifier().classify(text)!)
        var word = WordEntry(headword: text)
        word.senses = [.init(partOfSpeech: "adj.", meaning: "快乐的")]
        word.usPhonetic = "ˈhæpi"
        result.word = word
        return result
    }

    func testFailedBookmarkChangesRollBackAndRetryOnce() throws {
        var shouldFail = false
        let store = RecordStore(inMemory: true, saveContext: { context in
            if shouldFail { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        })
        var changes = 0
        store.onVocabularyChange = { changes += 1 }

        shouldFail = true
        XCTAssertFalse(store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的"))
        XCTAssertNil(store.vocabularyItem(for: "happy"))
        XCTAssertNotNil(store.saveError)
        XCTAssertEqual(changes, 0)

        shouldFail = false
        XCTAssertTrue(store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的"))
        XCTAssertTrue(store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的"))
        let saved = try XCTUnwrap(store.vocabularyItem(for: "happy"))
        XCTAssertEqual(changes, 1)
        XCTAssertNil(store.saveError)

        shouldFail = true
        XCTAssertFalse(store.removeVocabulary(word: "happy"))
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.persistentModelID, saved.persistentModelID)
        XCTAssertNotNil(store.saveError)
        XCTAssertEqual(changes, 1)

        shouldFail = false
        XCTAssertTrue(store.removeVocabulary(word: "happy"))
        XCTAssertNil(store.vocabularyItem(for: "happy"))
        XCTAssertEqual(changes, 2)
    }

    func testFailedHistoryDeletesRollBackAndRetryOnce() throws {
        var shouldFail = false
        let store = RecordStore(inMemory: true, saveContext: { context in
            if shouldFail { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        })
        let happyID = try XCTUnwrap(store.record(result("happy"))).persistentModelID
        let went = try XCTUnwrap(store.record(result("went")))
        let glance = try XCTUnwrap(store.record(result("glance")))
        shouldFail = true

        XCTAssertFalse(store.deleteLookup(id: happyID))
        XCTAssertFalse(store.delete([went, glance]))
        XCTAssertEqual(store.lookupCount(for: "happy"), 1)
        XCTAssertEqual(store.lookupCount(for: "went"), 1)
        XCTAssertEqual(store.lookupCount(for: "glance"), 1)
        XCTAssertNotNil(store.saveError)

        shouldFail = false
        XCTAssertTrue(store.deleteLookup(id: happyID))
        XCTAssertTrue(store.deleteLookup(id: happyID))
        XCTAssertTrue(store.delete([went, glance]))
        XCTAssertEqual(store.lookupCount(for: "happy"), 0)
        XCTAssertEqual(store.lookupCount(for: "went"), 0)
        XCTAssertEqual(store.lookupCount(for: "glance"), 0)
        XCTAssertNil(store.saveError)
    }

    func testVocabularyMeaningUsesTranslationAndRepairsAnOldBlankCard() throws {
        let store = RecordStore(inMemory: true)
        var fallback = LookupResult(query: QueryClassifier().classify("glance")!)
        fallback.word = WordEntry(headword: "glance", senses: [.init(partOfSpeech: "n.", meaning: " ")])
        XCTAssertTrue(fallback.meaning.isEmpty)

        fallback.translation = SentenceTranslation(source: "glance", translated: "一瞥")
        XCTAssertEqual(fallback.meaning, "一瞥")
        XCTAssertEqual(result("happy").meaning, "adj. 快乐的")
        store.addVocabulary(word: "Glance", phonetic: "", meaning: "")
        let item = try XCTUnwrap(store.vocabularyItem(for: "glance"))
        item.reviewCount = 2
        try store.context.save()
        store.fillMissingVocabularyMeaning(from: fallback)
        XCTAssertEqual(item.meaning, "一瞥")
        XCTAssertEqual(item.reviewCount, 2)
    }

    func testCancelledLookupCannotRecordBeforeImmediateRetry() async throws {
        let store = RecordStore(inMemory: true)
        let cancelled = Task {
            do { try await Task.sleep(for: .seconds(10)) } catch is CancellationError {}
            return store.record(result("happy"))
        }
        cancelled.cancel()
        let cancelledRecord = try await cancelled.value
        XCTAssertNil(cancelledRecord)
        XCTAssertNotNil(store.record(result("went")))
        XCTAssertNotNil(store.record(result("happy")))
        XCTAssertEqual(store.lookupCount(for: "happy"), 1)
        XCTAssertEqual(store.lookupCount(for: "went"), 1)
    }

    func testDedupeWithinOneMinute() {
        let store = RecordStore(inMemory: true)
        let start = Date()
        XCTAssertNotNil(store.record(result("happy"), now: start))
        XCTAssertNil(store.record(result("happy"), now: start.addingTimeInterval(30)))
        XCTAssertNotNil(store.record(result("happy"), now: start.addingTimeInterval(90)))
        XCTAssertNotNil(store.record(result("went"), now: start.addingTimeInterval(91)))
        XCTAssertEqual(store.lookupCount(for: "happy"), 2)
        XCTAssertEqual(store.lookupCount(for: "went"), 1)
    }

    func testVocabularyToggleAndGrade() {
        let store = RecordStore(inMemory: true)
        store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐的")
        let item = try! XCTUnwrap(store.vocabularyItem(for: "Happy"))
        XCTAssertEqual(store.dueVocabulary().count, 1)
        store.grade(item, .remembered)
        XCTAssertEqual(item.step, 1)
        XCTAssertTrue(store.dueVocabulary().isEmpty)
        store.removeVocabulary(word: "happy")
        XCTAssertNil(store.vocabularyItem(for: "happy"))
    }

    func testAddIsIdempotentAndRemoveActsOnExistingWord() {
        let store = RecordStore(inMemory: true)
        var changes = 0
        store.onVocabularyChange = { changes += 1 }
        store.addVocabulary(word: "Glance", phonetic: "", meaning: "一瞥")
        store.addVocabulary(word: "glance", phonetic: "", meaning: "")
        XCTAssertEqual(try! store.context.fetchCount(FetchDescriptor<VocabularyItem>()), 1)
        store.removeVocabulary(word: "GLANCE")
        store.removeVocabulary(word: "glance")
        XCTAssertNil(store.vocabularyItem(for: "glance"))
        XCTAssertEqual(changes, 2)
    }

    func testDuplicateWordsMergeIntoTheOldestCopy() throws {
        let store = RecordStore(inMemory: true)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let old = VocabularyItem(word: "Glance", phonetic: "", meaning: "", now: start)
        old.tags = ["雅思"]
        old.reviewCount = 2
        old.lastReviewedAt = start.addingTimeInterval(100)
        old.step = 1
        let newer = VocabularyItem(word: "glance", phonetic: "ɡlæns", meaning: "一瞥", now: start.addingTimeInterval(50))
        newer.tags = ["日常", "雅思"]
        newer.reviewCount = 3
        newer.lastReviewedAt = start.addingTimeInterval(200)
        newer.step = 3
        newer.dueAt = start.addingTimeInterval(9_000)
        store.context.insert(old)
        store.context.insert(newer)
        store.removeDuplicateVocabulary()
        let items = try store.context.fetch(FetchDescriptor<VocabularyItem>())
        XCTAssertEqual(items.count, 1)
        let kept = try XCTUnwrap(items.first)
        XCTAssertEqual(kept.word, "Glance")
        XCTAssertEqual(kept.tags, ["雅思", "日常"])
        XCTAssertEqual(kept.step, 3)
        XCTAssertEqual(kept.dueAt, start.addingTimeInterval(9_000))
        XCTAssertEqual(kept.reviewCount, 5)
        XCTAssertEqual(kept.phonetic, "ɡlæns")
        XCTAssertEqual(kept.meaning, "一瞥")
    }

    func testMasteredStepFollowsTheScheduleLength() {
        let key = AppSettings.reviewIntervalsKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        UserDefaults.standard.set("1, 3", forKey: key)
        XCTAssertEqual(VocabularyItem.masteredStep, 1)
        let item = VocabularyItem(word: "happy", phonetic: "", meaning: "")
        item.step = 1
        item.dueAt = Date().addingTimeInterval(86_400)
        XCTAssertEqual(VocabularyView.status(of: item), .mastered)
        XCTAssertEqual(VocabularyView.level(of: item), 3)
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(VocabularyItem.masteredStep, 4)
    }
}

final class TSVExporterTests: XCTestCase {
    func testRowsGroupAndSort() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let records = [
            LookupRecord(text: "happy", kind: .word, language: .english, date: base),
            LookupRecord(text: "happy", kind: .word, language: .english, date: base.addingTimeInterval(100)),
            LookupRecord(text: "went", kind: .word, language: .english, date: base.addingTimeInterval(50)),
            LookupRecord(text: "How are you?", kind: .sentence, language: .english, date: base),
        ]
        records[1].meaning = "adj. 快乐的\n幸福的"
        let rows = TSVExporter.wordRows(from: records)
        XCTAssertEqual(rows.map(\.word), ["happy", "went"])
        XCTAssertEqual(rows.first?.count, 2)
        XCTAssertEqual(rows.first?.meaning, "adj. 快乐的\n幸福的")

        let tsv = TSVExporter.wordsTSV(rows)
        let firstLine = try! XCTUnwrap(tsv.split(separator: "\n").first { !$0.hasPrefix("#") })
        XCTAssertEqual(firstLine.split(separator: "\t", omittingEmptySubsequences: false).count, TSVExporter.wordFields.count)
        XCTAssertTrue(firstLine.contains("adj. 快乐的<br>幸福的"))
    }

    func testFieldsComeFromNewestNonEmptyLookupAcrossCaseVariants() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func lookup(_ text: String, _ offset: TimeInterval, meaning: String = "", phonetic: String = "") -> LookupRecord {
            let record = LookupRecord(text: text, kind: .word, language: .english, date: base.addingTimeInterval(offset))
            record.meaning = meaning
            record.phonetic = phonetic
            return record
        }
        // The newest lookup failed and left an empty record.
        let failedLatest = [lookup("happy", 0, meaning: "快乐的"), lookup("happy", 10)]
        XCTAssertEqual(TSVExporter.wordRows(from: failedLatest).first?.meaning, "快乐的")

        let records = failedLatest + [
            lookup("glance", 0, meaning: "旧义", phonetic: "old"),
            lookup("Glance", 20, meaning: "新义"),
            lookup("glance", 30),
        ]
        let items = [VocabularyItem(word: "Glance", phonetic: "", meaning: "条目义"),
                     VocabularyItem(word: "happy", phonetic: "", meaning: "条目义"),
                     VocabularyItem(word: "new", phonetic: "n", meaning: "条目义")]
        let rows = TSVExporter.vocabularyRows(records: records, vocabulary: items, tags: [])
        XCTAssertEqual(rows[0].meaning, "新义")
        XCTAssertEqual(rows[0].phonetic, "old")
        XCTAssertEqual(rows[0].count, 3)
        XCTAssertEqual(rows[1].meaning, "快乐的")
        // No lookup at all: the vocabulary item supplies the fields.
        XCTAssertEqual(rows[2].meaning, "条目义")
        XCTAssertEqual(rows[2].phonetic, "n")
        // Lookups exist but none has a meaning: the item fills it.
        let blank = TSVExporter.vocabularyRows(records: [lookup("new", 0)], vocabulary: [items[2]], tags: [])
        XCTAssertEqual(blank[0].meaning, "条目义")
    }
}

final class LookupMergeTests: XCTestCase {
    func testOfflineFillsGapsAndLemmaWins() {
        var youdao = WordEntry(headword: "went")
        youdao.senses = [.init(partOfSpeech: "v.", meaning: "去")]
        youdao.prototype = "wend"
        var offline = WordEntry(headword: "went")
        offline.prototype = "go"
        offline.englishDefinition = "past of go"
        offline.forms = [.init(name: "过去式", value: "went")]

        let merged = LookupService.merge(primary: youdao, fallback: offline)
        XCTAssertEqual(merged.senses, youdao.senses)
        XCTAssertEqual(merged.prototype, "go")
        XCTAssertEqual(merged.englishDefinition, "past of go")
        XCTAssertEqual(merged.forms.count, 1)
        XCTAssertEqual(LookupService.merge(primary: youdao, fallback: nil).prototype, "wend")
    }
}

final class YoudaoDecodingTests: XCTestCase {
    func testDecryptRoundTripFailsCleanlyOnGarbage() {
        XCTAssertNil(YoudaoClient.decrypt("not base64!!", key: "k", iv: "v"))
    }

    func testDecodesDictionarySubset() throws {
        let json = """
        {"ec":{"word":{"usphone":"ˈhæpi","trs":[{"pos":"adj.","tran":"快乐的"}],
          "wfs":[{"wf":{"name":"比较级","value":"happier"}}]}},
         "rel_word":{"rels":[{"rel":{"pos":"n.","words":[{"word":"happiness","tran":"幸福"}]}}]},
         "blng_sents_part":{"sentence-pair":[{"sentence":"Be happy.","sentence-translation":"要快乐。"}]}}
        """
        let entry = try XCTUnwrap(JSONDecoder().decode(YoudaoDictResponse.self, from: Data(json.utf8)).wordEntry(for: "happy"))
        XCTAssertEqual(entry.usPhonetic, "ˈhæpi")
        XCTAssertEqual(entry.forms.first?.value, "happier")
        XCTAssertEqual(entry.relatedGroups.first?.words.first?.text, "happiness")
        XCTAssertEqual(entry.examples.first?.translation, "要快乐。")
    }
}


/// A view that writes its "selection" into the private pasteboard the reader hands it.
private final class PasteboardWritingView: NSView {
    @objc(writeSelectionToPasteboard:types:)
    func writeSelection(to pasteboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        pasteboard.clearContents()
        pasteboard.setString("written by responder", forType: .string)
        return true
    }
}

@MainActor
final class InAppSelectionTests: XCTestCase {
    func testReadsSelectedTextWithoutChangingClipboard() async {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.blaine.glancedict.tests.\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("unrelated", forType: .string)
        let before = pasteboard.pasteboardItems?.map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
                item.data(forType: type).map { (type, $0) }
            })
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let textView = NSTextView(frame: window.contentView!.bounds)
        textView.string = "glance happy"
        window.contentView = textView
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: 7, length: 5))

        let selected = await SelectionReader.selectedTextInApp(in: window)
        XCTAssertEqual(selected, "happy")
        let after = pasteboard.pasteboardItems?.map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
                item.data(forType: type).map { (type, $0) }
            })
        }
        XCTAssertEqual(after, before)

        textView.setSelectedRange(NSRange(location: 0, length: 0))
        let emptySelection = await SelectionReader.selectedTextInApp(in: window)
        XCTAssertNil(emptySelection, "A missing selection must not query stale clipboard contents")
    }

    func testResponderThatWritesIntoAPrivatePasteboardIsRead() async {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = PasteboardWritingView(frame: window.contentView!.bounds)
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)

        let selected = await SelectionReader.selectedTextInApp(in: window)
        XCTAssertEqual(selected, "written by responder")
    }
}


final class AppTypographyTests: XCTestCase {
    func testFontScalingKeepsHierarchyAndBounds() {
        XCTAssertEqual(AppTypography.pointSize(28, bodySize: 13), 28)
        XCTAssertEqual(AppTypography.pointSize(13, bodySize: 18), 18)
        XCTAssertEqual(AppTypography.pointSize(26, bodySize: 18), 36)
        XCTAssertEqual(AppTypography.pointSize(13, bodySize: 0), 12)
        XCTAssertEqual(AppTypography.pointSize(13, bodySize: 100), 22)
        XCTAssertEqual(AppTypography.pointSize(18, bodySize: 13, maximumSize: 22), 18)
        XCTAssertEqual(AppTypography.pointSize(18, bodySize: 22, maximumSize: 22), 22)
    }
}

/// A stand-in for the real pasteboard and frontmost app, so the monitor can be tested without
/// touching the user's clipboard or the apps they have open.
private final class DoubleCopyProbe {
    var changeCount = 1
    var text: String? = "old clipboard"
    var frontmost: pid_t? = 42
    var ownPID: pid_t = 99
    /// What Accessibility would report for the frontmost app, nil when it exposes no selection.
    var selection: String?

    func copy(_ text: String) {
        self.text = text
        changeCount += 1
    }

    func makeMonitor() -> DoubleCopyMonitor {
        let monitor = DoubleCopyMonitor()
        monitor.frontmostApplicationPID = { [unowned self] in self.frontmost }
        monitor.pasteboardChangeCount = { [unowned self] in self.changeCount }
        monitor.pasteboardString = { [unowned self] in self.text }
        monitor.selectedText = { [unowned self] in self.selection }
        monitor.ownProcessIdentifier = ownPID
        monitor.settleDelay = 0.01
        monitor.settleChecks = 2
        return monitor
    }

    func send(_ monitor: DoubleCopyMonitor, key: Int64 = 8, at seconds: Double,
              flags: CGEventFlags = .maskCommand, repeated: Bool = false, marker: Int64 = 0) {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: true)!
        event.flags = flags
        event.timestamp = UInt64(seconds * 1_000_000_000)
        event.setIntegerValueField(.keyboardEventAutorepeat, value: repeated ? 1 : 0)
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        monitor.observe(type: .keyDown, event: event)
        XCTAssertEqual(event.getIntegerValueField(.keyboardEventKeycode), key)
        XCTAssertEqual(event.flags, flags)
        XCTAssertEqual(event.timestamp, UInt64(seconds * 1_000_000_000))
    }
}

final class DoubleCopyMonitorTests: XCTestCase {
    func testOnlyRealDoubleCommandCTriggersWithoutMutatingEvents() {
        let probe = DoubleCopyProbe()
        // This app copies asynchronously, so Accessibility is the witness for the late first copy.
        probe.selection = "happy"
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "one double-copy")
        fired.assertForOverFulfill = true
        monitor.onDoubleCopy = { text in
            XCTAssertEqual(text, "happy")
            fired.fulfill()
        }
        // Ordinary letters, autorepeat and our simulated copies must not count.
        probe.send(monitor, key: 34, at: 1.0, flags: [])
        probe.send(monitor, key: 8, at: 1.1, repeated: true)
        probe.send(monitor, key: 8, at: 1.2, marker: DoubleCopyMonitor.syntheticEventMarker)
        probe.send(monitor, key: 8, at: 2.0)
        probe.send(monitor, key: 8, at: 2.1, flags: [.maskCommand, .maskShift])
        probe.send(monitor, key: 8, at: 2.2)
        probe.copy("happy")
        probe.send(monitor, key: 8, at: 2.3)
        probe.send(monitor, key: 8, at: 2.4)
        wait(for: [fired], timeout: 1)
    }

    func testStoppingClearsThePendingFirstCopy() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "stop drops the first copy")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }
        probe.send(monitor, at: 3.0)
        monitor.stop()
        probe.copy("happy")
        probe.send(monitor, at: 3.1)
        wait(for: [fired], timeout: 0.3)
    }

    func testTwoRealCopiesLookUpOnceWithTheNewestText() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "one lookup")
        fired.assertForOverFulfill = true
        monitor.onDoubleCopy = { text in
            XCTAssertEqual(text, "glance")
            fired.fulfill()
        }
        probe.send(monitor, at: 5.0)
        probe.copy("glance")
        probe.send(monitor, at: 5.1)
        probe.copy("glance")
        wait(for: [fired], timeout: 1)
    }

    func testSingleUnrelatedWriteBetweenKeysCannotTriggerLookup() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let unexpected = expectation(description: "one clipboard version cannot witness two copies")
        unexpected.isInverted = true
        monitor.onDoubleCopy = { _ in unexpected.fulfill() }
        probe.send(monitor, at: 5)
        probe.copy("unrelated")
        probe.send(monitor, at: 5.1)
        wait(for: [unexpected], timeout: 0.2)
    }

    func testNoSelectionLeavesTheOldClipboardAlone() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "no lookup for an unchanged clipboard")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }
        probe.send(monitor, at: 6.0)
        probe.send(monitor, at: 6.1)
        wait(for: [fired], timeout: 0.2)
    }

    func testSwitchingAppBetweenCopiesDoesNotLookUp() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "no lookup across apps")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }
        probe.send(monitor, at: 7.0)
        probe.copy("happy")
        probe.frontmost = 43
        probe.send(monitor, at: 7.1)
        wait(for: [fired], timeout: 0.2)
    }

    func testSwitchingAwayBeforeThePasteboardSettlesDoesNotLookUp() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "no lookup after leaving the app")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }
        probe.send(monitor, at: 8.0)
        probe.copy("happy")
        probe.send(monitor, at: 8.1)
        probe.frontmost = 43
        wait(for: [fired], timeout: 0.2)
    }

    func testKeysTypedInsideGlanceDictNeverLookUp() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        let fired = expectation(description: "own windows are ignored")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }
        probe.frontmost = probe.ownPID
        probe.send(monitor, at: 9.0)
        probe.copy("happy")
        probe.send(monitor, at: 9.1)
        wait(for: [fired], timeout: 0.2)
    }

    func testUnrelatedAsyncWriteAfterTheDoubleCopyIsNotLookedUp() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        monitor.settleDelay = 0.05
        let fired = expectation(description: "another app's write is not a lookup")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }

        probe.send(monitor, at: 10.0)
        probe.copy("glance")
        probe.send(monitor, at: 10.1)
        // The user, or a clipboard manager, copies something else while the pasteboard settles.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
            probe.copy("someone else's text")
        }
        wait(for: [fired], timeout: 0.4)
    }

    func testAsynchronousFirstCopyIsConfirmedByAccessibility() {
        let probe = DoubleCopyProbe()
        probe.selection = "glance"
        let monitor = probe.makeMonitor()
        monitor.settleDelay = 0.05
        let fired = expectation(description: "AX confirms the async copy")
        monitor.onDoubleCopy = { text in
            XCTAssertEqual(text, "glance")
            fired.fulfill()
        }
        // Neither copy has landed when the second key arrives; only AX can vouch for the new text.
        probe.send(monitor, at: 11.0)
        probe.send(monitor, at: 11.1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
            probe.copy("glance")
        }
        wait(for: [fired], timeout: 0.5)
    }

    func testStoppingTheMonitorCancelsAQueuedCheck() {
        let probe = DoubleCopyProbe()
        let monitor = probe.makeMonitor()
        monitor.settleDelay = 0.05
        let fired = expectation(description: "stopping invalidates the queued callback")
        fired.isInverted = true
        monitor.onDoubleCopy = { _ in fired.fulfill() }

        probe.send(monitor, at: 12.0)
        probe.copy("glance")
        probe.send(monitor, at: 12.1)
        monitor.stop()
        wait(for: [fired], timeout: 0.3)
    }
}

/// Lets a test keep a fetch suspended inside the cache actor while it calls `clear()` or starts a
/// second request, without relying on timing or on cooperative-pool thread counts.
private actor TestGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }
}

private actor TestLatch {
    private var didSignal = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        didSignal = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }

    func wait() async {
        if didSignal { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

private actor FetchCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

final class WordLookupCacheTests: XCTestCase {
    func testConcurrentQueriesShareOneFetch() async throws {
        actor FetchCount {
            var count = 0
            func fetch() async throws -> WordEntry? {
                count += 1
                try await Task.sleep(nanoseconds: 30_000_000)
                return WordEntry(headword: "happy", senses: [.init(meaning: "快乐")])
            }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder)
        let count = FetchCount()
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        async let first = cache.entry(for: query) { try await count.fetch() }
        async let second = cache.entry(for: query) { try await count.fetch() }
        let results = try await [first, second]
        XCTAssertEqual(results.compactMap { $0 }.count, 2)
        let calls = await count.count
        XCTAssertEqual(calls, 1)
    }

    func testCompleteEntryPersistsAcrossInstancesAndKeepsCaseSeparate() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let query = ClassifiedQuery(text: "US", kind: .word, language: .english)
        var word = WordEntry(headword: "US")
        word.senses = [.init(meaning: "美国")]
        word.examples = [.init(source: "the US", translation: "美国")]
        let stored = word
        let first = WordLookupCache(directory: folder)
        _ = try await first.entry(for: query) { stored }
        let reopened = WordLookupCache(directory: folder)
        let cached = try await reopened.entry(for: query) {
            XCTFail("Cache hit must not access network")
            return nil
        }
        XCTAssertEqual(cached?.senses.first?.meaning, "美国")
        XCTAssertEqual(cached?.examples.first?.source, "the US")
        let lower = ClassifiedQuery(text: "us", kind: .word, language: .english)
        let miss = try await reopened.entry(for: lower) { nil }
        XCTAssertNil(miss)
    }

    func testUnreadableCachedEntryIsFetchedAgain() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        let word = WordEntry(headword: "happy", senses: [.init(meaning: "快乐")])
        _ = try await WordLookupCache(directory: folder).entry(for: query) { word }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        try Data("not JSON".utf8).write(to: XCTUnwrap(files.first))

        let refreshed = WordEntry(headword: "happy", senses: [.init(meaning: "开心")])
        let result = try await WordLookupCache(directory: folder).entry(for: query) { refreshed }
        XCTAssertEqual(result?.senses, refreshed.senses)
        let persisted = try await WordLookupCache(directory: folder).entry(for: query) { nil }
        XCTAssertEqual(persisted?.senses, refreshed.senses)
    }

    func testCacheWriteFailureDoesNotDiscardFetchedEntry() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder) // A file at the directory path prevents caching.
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        let word = WordEntry(headword: "happy", senses: [.init(meaning: "快乐")])
        let result = try await WordLookupCache(directory: folder).entry(for: query) { word }
        XCTAssertEqual(result?.senses, word.senses)
    }

    func testFailedAndEmptyLookupsAreRetried() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder)
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        do {
            _ = try await cache.entry(for: query) { throw URLError(.notConnectedToInternet) }
            XCTFail("Network error must stay visible")
        } catch { XCTAssertTrue(error is URLError) }
        _ = try await cache.entry(for: query) { WordEntry(headword: "happy") }
        let result = try await cache.entry(for: query) {
            WordEntry(headword: "happy", senses: [.init(meaning: "快乐")])
        }
        XCTAssertEqual(result?.senses.first?.meaning, "快乐")
    }

    func testCorruptCacheFileIsReplacedAndWriteFailureKeepsTheEntry() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        let fresh = WordEntry(headword: "happy", senses: [.init(meaning: "快乐")])
        let cache = WordLookupCache(directory: folder)
        _ = try await cache.entry(for: query) { fresh }
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            try Data("not json".utf8).write(to: file)
        }
        let recovered = try await cache.entry(for: query) { fresh }
        XCTAssertEqual(recovered?.senses.first?.meaning, "快乐")
        let reread = try await cache.entry(for: query) {
            XCTFail("The repaired file must be a cache hit")
            return nil
        }
        XCTAssertEqual(reread?.senses.first?.meaning, "快乐")

        // A directory path that is really a file cannot be created, but the entry still comes back.
        let blocked = folder.appendingPathComponent("blocked")
        try Data().write(to: blocked)
        let unwritable = WordLookupCache(directory: blocked)
        let entry = try await unwritable.entry(for: query) { fresh }
        XCTAssertEqual(entry?.senses.first?.meaning, "快乐")
    }

    func testCapacityEvictsOldestEntriesFirst() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder, limits: WordLookupCache.Limits(maxEntries: 3, maxBytes: 1_000_000))
        for index in 0..<6 {
            let query = ClassifiedQuery(text: "word\(index)", kind: .word, language: .english)
            let word = WordEntry(headword: "word\(index)", senses: [.init(meaning: "m\(index)")])
            _ = try await cache.entry(for: query) { word }
            // Distinct modification dates, so "oldest first" means the earliest lookup.
            try await Task.sleep(nanoseconds: 15_000_000)
        }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        XCTAssertLessThanOrEqual(files.count, 3)
        let usage = await cache.diskUsageBytes()
        XCTAssertLessThanOrEqual(usage, 1_000_000)

        let newest = ClassifiedQuery(text: "word5", kind: .word, language: .english)
        let kept = try await cache.entry(for: newest) {
            XCTFail("The newest entry must not be evicted")
            return nil
        }
        XCTAssertEqual(kept?.senses.first?.meaning, "m5")
        let oldest = ClassifiedQuery(text: "word0", kind: .word, language: .english)
        let evicted = try await cache.entry(for: oldest) {
            WordEntry(headword: "word0", senses: [.init(meaning: "fetched again")])
        }
        XCTAssertEqual(evicted?.senses.first?.meaning, "fetched again")
    }

    func testConcurrentLookupsStayWithinCapacity() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder, limits: WordLookupCache.Limits(maxEntries: 10, maxBytes: 1_000_000))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<40 {
                group.addTask {
                    let query = ClassifiedQuery(text: "word\(index)", kind: .word, language: .english)
                    _ = try await cache.entry(for: query) {
                        WordEntry(headword: "word\(index)", senses: [.init(meaning: "m\(index)")])
                    }
                }
            }
            try await group.waitForAll()
        }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        XCTAssertLessThanOrEqual(files.count, 10)
    }

    func testOldEntryIsRefreshedAndOfflineFallsBackToIt() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder)
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        _ = try await cache.entry(for: query) { WordEntry(headword: "happy", senses: [.init(meaning: "快乐")]) }

        let refreshed = try await cache.entry(for: query, maxAge: 0) {
            WordEntry(headword: "happy", senses: [.init(meaning: "开心")])
        }
        XCTAssertEqual(refreshed?.senses.first?.meaning, "开心")

        // Offline: the refresh fails, the old entry is still returned instead of an error.
        let offline = try await cache.entry(for: query, maxAge: 0) { throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(offline?.senses.first?.meaning, "开心")

        // A failed refresh must not have deleted the file.
        let reread = try await WordLookupCache(directory: folder).entry(for: query) { nil }
        XCTAssertEqual(reread?.senses.first?.meaning, "开心")
    }

    func testFilesWrittenByEarlierBuildsRemainCacheHits() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // sha256("1|english|happy"), the key this cache has used since its first version.
        let legacyKey = "8cd547efd0f7cffa83ed9fb0d5606a0ff4b174df753c2a37fe1ea246378e6f8b"
        let word = WordEntry(headword: "happy", senses: [.init(meaning: "旧缓存")])
        try JSONEncoder().encode(word).write(to: folder.appendingPathComponent(legacyKey).appendingPathExtension("json"))

        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        let cached = try await WordLookupCache(directory: folder).entry(for: query) {
            XCTFail("An old file must still be a cache hit")
            return nil
        }
        XCTAssertEqual(cached?.senses.first?.meaning, "旧缓存")
    }

    func testClearDuringAStartedFetchDoesNotWriteItBack() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder)
        let gate = TestGate()
        let started = TestLatch()
        let word = WordEntry(headword: "happy", senses: [.init(meaning: "快乐")])
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)

        async let pending = cache.entry(for: query) {
            await started.signal()
            // A fetch that ignores cancellation: only the cache generation may stop the write.
            await gate.wait()
            return word
        }
        await started.wait()
        await cache.clear()
        await gate.open()

        let result = try await pending
        XCTAssertEqual(result?.senses.first?.meaning, "快乐", "The caller still gets its own fetch result")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "json" } ?? []
        XCTAssertTrue(files.isEmpty, "A fetch that started before clear() must not repopulate the cache")
    }

    func testAnOldRequestCannotRemoveANewPendingOne() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = WordLookupCache(directory: folder)
        let query = ClassifiedQuery(text: "happy", kind: .word, language: .english)
        let firstGate = TestGate()
        let firstStarted = TestLatch()
        let secondGate = TestGate()
        let secondStarted = TestLatch()
        let counter = FetchCounter()
        let firstWord = WordEntry(headword: "happy", senses: [.init(meaning: "first")])
        let secondWord = WordEntry(headword: "happy", senses: [.init(meaning: "second")])

        async let first = cache.entry(for: query) {
            await counter.increment()
            await firstStarted.signal()
            await firstGate.wait()
            return firstWord
        }
        await firstStarted.wait()
        await cache.clear()

        async let second = cache.entry(for: query) {
            await counter.increment()
            await secondStarted.signal()
            await secondGate.wait()
            return secondWord
        }
        await secondStarted.wait()

        // The old request returns now; its `defer` must leave the new pending request alone.
        await firstGate.open()
        _ = try await first

        async let third = cache.entry(for: query) {
            await counter.increment()
            return WordEntry(headword: "happy", senses: [.init(meaning: "third")])
        }
        await secondGate.open()
        let results = try await [second, third]

        let calls = await counter.count
        XCTAssertEqual(calls, 2, "The third lookup must join the second, not start a third fetch")
        XCTAssertEqual(results.map { $0?.senses.first?.meaning }, ["second", "second"])
    }
}

final class FeedbackMailTests: XCTestCase {
    func testMailtoEncodesSubjectAndBody() throws {
        let url = FeedbackMail.url(version: "1.2.0", build: "29", macOSVersion: "26.2.0", model: "Mac16,1")
        let text = url.absoluteString
        XCTAssertTrue(text.hasPrefix("mailto:blainehuang@outlook.com?subject="))
        // Only unreserved characters, `%`, and the separators between the two fields appear unencoded.
        let query = try XCTUnwrap(text.split(separator: "?", maxSplits: 1).last)
        XCTAssertEqual(query.filter { $0 == "&" }.count, 1)
        XCTAssertFalse(query.contains(" ") || query.contains("\n") || query.contains("+") || query.contains(","))
        XCTAssertTrue(query.contains("%0D%0A"))

        let fields = Dictionary(uniqueKeysWithValues: query.split(separator: "&").map { pair in
            let parts = pair.split(separator: "=", maxSplits: 1)
            return (String(parts[0]), String(parts[1]).removingPercentEncoding!)
        })
        XCTAssertEqual(fields["subject"], "GlanceDict 反馈（1.2.0 Build 29）")
        let body = try XCTUnwrap(fields["body"])
        XCTAssertTrue(body.hasPrefix("遇到的问题 / 建议：\r\n"))
        XCTAssertTrue(body.contains("复现步骤（如有）："))
        XCTAssertTrue(body.hasSuffix("GlanceDict 1.2.0 (Build 29)\r\nmacOS 26.2.0\r\nMac 机型：Mac16,1"))
    }

    func testEncodingKeepsReservedCharactersOutOfTheURL() {
        XCTAssertEqual(FeedbackMail.encoded("a&b=c+d /e?"), "a%26b%3Dc%2Bd%20%2Fe%3F")
    }

    func testHardwareModelIsReadable() {
        XCTAssertFalse(FeedbackMail.hardwareModel().isEmpty)
    }
}

/// A scratch pasteboard keeps these tests away from the clipboard the user is really using.
@MainActor
final class SelectionReaderClipboardTests: XCTestCase {
    private func scratchPasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("com.blaine.glancedict.tests.\(UUID().uuidString)"))
    }

    func testNoCopyLeavesTheClipboardUntouched() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        pasteboard.setString("user text", forType: .string)
        let before = pasteboard.changeCount

        let read = await SelectionReader.selectedTextViaCopy(pasteboard: pasteboard) {}

        XCTAssertNil(read, "No selection must not return the old clipboard")
        XCTAssertEqual(pasteboard.changeCount, before)
        XCTAssertEqual(pasteboard.string(forType: .string), "user text")
    }

    func testCopiedSelectionIsReadAndTheOldClipboardIsPutBack() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        pasteboard.setString("user text", forType: .string)

        let read = await SelectionReader.selectedTextViaCopy(pasteboard: pasteboard, verify: { "happy" }) {
            pasteboard.clearContents()
            pasteboard.setString("  happy  ", forType: .string)
        }

        XCTAssertEqual(read, .text("happy"))
        XCTAssertEqual(pasteboard.string(forType: .string), "user text")
    }

    func testAWriteThatAccessibilityCannotConfirmIsLeftForTheUser() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        pasteboard.setString("user text", forType: .string)

        // The pasteboard changes while we wait, but it is the user's own fresh copy, not our simulated
        // ⌘C: Accessibility still reports no selection.
        let read = await SelectionReader.selectedTextViaCopy(pasteboard: pasteboard, verify: { nil }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
                pasteboard.clearContents()
                pasteboard.setString("the user's new copy", forType: .string)
            }
        }

        XCTAssertEqual(read, .unverifiedCandidate("the user's new copy"))
        XCTAssertEqual(pasteboard.string(forType: .string), "the user's new copy",
                       "An unverified write must never be restored over")
    }

    func testANewerCopyIsNotOverwrittenByTheRestore() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        pasteboard.setString("user text", forType: .string)
        let saved = try! XCTUnwrap(SelectionReader.snapshot(pasteboard))

        pasteboard.clearContents()
        pasteboard.setString("what we copied", forType: .string)
        let writtenByCopy = pasteboard.changeCount
        // The user, or another app, copies something new while the lookup is still reading.
        pasteboard.clearContents()
        pasteboard.setString("newer", forType: .string)

        XCTAssertFalse(SelectionReader.restore(saved, to: pasteboard, ifChangeCount: writtenByCopy))
        XCTAssertEqual(pasteboard.string(forType: .string), "newer")
    }

    func testRestorePutsBackEveryRepresentationWhenNothingNewerArrived() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        let original = NSPasteboardItem()
        original.setString("user text", forType: .string)
        original.setString("<b>user text</b>", forType: .html)
        pasteboard.writeObjects([original])
        let saved = try! XCTUnwrap(SelectionReader.snapshot(pasteboard))

        pasteboard.clearContents()
        pasteboard.setString("copied", forType: .string)
        XCTAssertTrue(SelectionReader.restore(saved, to: pasteboard, ifChangeCount: pasteboard.changeCount))
        XCTAssertEqual(pasteboard.string(forType: .string), "user text")
        XCTAssertEqual(pasteboard.string(forType: .html), "<b>user text</b>")
    }

    func testPromisedItemsAreNotClobberedByASimulatedCopy() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        let promised = NSPasteboardItem()
        promised.setString("file:///tmp/report.pdf", forType: .string)
        promised.setData(Data(), forType: NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url"))
        pasteboard.writeObjects([promised])

        XCTAssertNil(SelectionReader.snapshot(pasteboard))
        let read = await SelectionReader.selectedTextViaCopy(pasteboard: pasteboard) {
            pasteboard.clearContents()
            pasteboard.setString("happy", forType: .string)
        }
        XCTAssertNil(read, "A clipboard that cannot be restored must be left alone")
        XCTAssertEqual(pasteboard.string(forType: .string), "file:///tmp/report.pdf")
    }

    func testImageClipboardIsRefusedFromItsTypesAlone() {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        let image = NSPasteboardItem()
        image.setData(Data(repeating: 0xFF, count: 1024), forType: .tiff)
        image.setString("a caption", forType: .string)
        pasteboard.writeObjects([image])

        // The TIFF is refused from the declared type, before the reader would materialise the image.
        XCTAssertNil(SelectionReader.snapshot(pasteboard))
    }

    func testPlainTextUnderAnotherUniformTypeIsStillRestorable() {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("user text", forType: NSPasteboard.PasteboardType("public.utf16-external-plain-text"))
        pasteboard.writeObjects([item])

        XCTAssertNotNil(SelectionReader.snapshot(pasteboard),
                        "A text UTI must not be refused like an image or file payload")
    }

    func testOversizedClipboardTextIsNotRead() {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        pasteboard.setString(String(repeating: "a", count: SelectionReader.maximumCopiedTextBytes + 1), forType: .string)
        XCTAssertNil(SelectionReader.copiedText(from: pasteboard))
        pasteboard.clearContents()
        pasteboard.setString("happy", forType: .string)
        XCTAssertEqual(SelectionReader.copiedText(from: pasteboard), "happy")
    }

    func testConcurrentSimulatedCopiesAreSerialized() async {
        let pasteboard = scratchPasteboard()
        pasteboard.clearContents()
        pasteboard.setString("user text", forType: .string)
        let verify = { pasteboard.string(forType: .string) }

        async let first = SelectionReader.selectedTextViaCopy(pasteboard: pasteboard, verify: verify) {
            pasteboard.clearContents()
            pasteboard.setString("alpha", forType: .string)
        }
        async let second = SelectionReader.selectedTextViaCopy(pasteboard: pasteboard, verify: verify) {
            pasteboard.clearContents()
            pasteboard.setString("beta", forType: .string)
        }
        let reads = await [first, second]
        let results = reads.compactMap { read -> String? in
            if case .text(let text) = read { return text }
            return nil
        }
        XCTAssertEqual(results.sorted(), ["alpha", "beta"])
        XCTAssertEqual(pasteboard.string(forType: .string), "user text")
    }
}

@MainActor
final class VocabularyExportEscapingTests: XCTestCase {
    private var row: TSVExporter.WordRow {
        TSVExporter.WordRow(word: "a<b>&c", phonetic: "ˈhæpi", meaning: "a < b & c > d \"quote\"\nline\ttab",
                            englishDefinition: "use <b>bold</b>", example: "x\ny", forms: "", count: 2,
                            lastLookup: Date(timeIntervalSince1970: 0), tags: ["one two"])
    }

    func testTSVEscapesHTMLBeforeTurningBreaksIntoMarkup() {
        let tsv = TSVExporter.wordsTSV([row])
        let field = tsv.split(separator: "\n").first { $0.hasPrefix("a&lt;b&gt;&amp;c") }
        let line = try! XCTUnwrap(field)
        XCTAssertTrue(line.contains("a &lt; b &amp; c &gt; d &quot;quote&quot;<br>line tab"))
        XCTAssertFalse(line.contains("a < b"))
        XCTAssertTrue(line.contains("use &lt;b&gt;bold&lt;/b&gt;"))
        XCTAssertTrue(line.contains("x<br>y"))
    }

    func testAnkiConnectBackUsesTheSameEscaping() {
        let back = AnkiConnectClient.backText(for: row)
        XCTAssertTrue(back.contains("a &lt; b &amp; c &gt; d &quot;quote&quot;<br>line tab"))
        XCTAssertFalse(back.contains("<b>bold</b>"))
        let note = AnkiConnectClient.note(for: row, deck: "deck", noteType: "Basic", front: "Front", back: "Back")
        let fields = note["fields"] as? [String: String]
        XCTAssertEqual(fields?["Front"], "a&lt;b&gt;&amp;c")
    }

    func testEscapingIsNotDoubleApplied() {
        XCTAssertEqual(TSVExporter.escapeHTML("&lt;"), "&amp;lt;")
        XCTAssertEqual(TSVExporter.clean("a & b"), "a &amp; b")
    }

    func testCSVGuardsFormulaPrefixesAndKeepsQuoting() {
        XCTAssertEqual(TSVExporter.csvField("=1+1"), "'=1+1")
        XCTAssertEqual(TSVExporter.csvField("+1"), "'+1")
        XCTAssertEqual(TSVExporter.csvField("-1"), "'-1")
        XCTAssertEqual(TSVExporter.csvField("@SUM(A1)"), "'@SUM(A1)")
        XCTAssertEqual(TSVExporter.csvField("=a,b"), "\"'=a,b\"")
        XCTAssertEqual(TSVExporter.csvField("a,b"), "\"a,b\"")
        XCTAssertEqual(TSVExporter.csvField("a\"b"), "\"a\"\"b\"")
        XCTAssertEqual(TSVExporter.csvField("happy"), "happy")
        XCTAssertEqual(TSVExporter.csvField("adj. 快乐的"), "adj. 快乐的")
    }

    func testCSVExportsTextThatSpreadsheetsDoNotRun() throws {
        let store = RecordStore(inMemory: true)
        let item = VocabularyItem(word: "=cmd", phonetic: "-x", meaning: "@sum", now: Date(timeIntervalSince1970: 0))
        store.context.insert(item)
        try store.context.save()
        let csv = TSVExporter.vocabularyCSV([item])
        XCTAssertTrue(csv.contains("'=cmd,'-x,'@sum,"))
    }
}

@MainActor
final class RecentWordLookupsTests: XCTestCase {
    private func store() -> RecordStore {
        RecordStore(inMemory: true,
                    defaults: UserDefaults(suiteName: "com.blaine.glancedict.tests.\(UUID().uuidString)")!)
    }

    /// More than the old 400-record scan cap of one repeated word, then a sentence, then distinct
    /// words: the sixth distinct word sits past the cap and must still be found.
    func testFindsSixDistinctWordsPastFourHundredRepeatedLookups() throws {
        let store = store()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 0..<450 {
            store.context.insert(LookupRecord(text: "glance", kind: .word, language: .english,
                                              date: start.addingTimeInterval(TimeInterval(1_000 + index))))
        }
        store.context.insert(LookupRecord(text: "a whole sentence", kind: .sentence, language: .english,
                                          date: start.addingTimeInterval(2_000)))
        let words = ["alpha", "beta", "gamma", "delta", "epsilon", "zeta"]
        for (offset, word) in words.enumerated() {
            store.context.insert(LookupRecord(text: word, kind: .word, language: .english,
                                              date: start.addingTimeInterval(TimeInterval(offset))))
        }
        try store.context.save()

        let found = store.recentWordLookups(limit: 6, batchSize: 40)
        XCTAssertEqual(found.map(\.text), ["glance", "zeta", "epsilon", "delta", "gamma", "beta"],
                       "The sentence is filtered in the store, and the cap cannot hide zeta")
        XCTAssertTrue(found.allSatisfy { $0.kind == .word })
    }

    func testStopsWhenTheHistoryReallyEnds() throws {
        let store = store()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        for (offset, word) in ["alpha", "beta"].enumerated() {
            store.context.insert(LookupRecord(text: word, kind: .word, language: .english,
                                              date: start.addingTimeInterval(TimeInterval(offset))))
        }
        try store.context.save()
        XCTAssertEqual(store.recentWordLookups(limit: 6, batchSize: 1).map(\.text), ["beta", "alpha"])
    }
}

@MainActor
final class RequeueAndRescheduleTests: XCTestCase {
    private func testDefaults() -> UserDefaults {
        UserDefaults(suiteName: "com.blaine.glancedict.tests.\(UUID().uuidString)")!
    }

    func testRequeueFailureIsReportedAndLeavesContentAndClaimAlone() throws {
        var shouldFail = false
        let defaults = testDefaults()
        let store = RecordStore(inMemory: true, saveContext: { context in
            if shouldFail { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        }, defaults: defaults)
        let record = LookupRecord(text: "happy", kind: .word, language: .english)
        record.meaning = "adj. 快乐的"
        store.context.insert(record)
        let item = VocabularyItem(word: "happy", phonetic: "", meaning: "快乐")
        store.context.insert(item)
        try store.context.save()

        shouldFail = true
        let outcome = store.requeueAllForUpload()
        XCTAssertFalse(outcome.isComplete)
        XCTAssertNotNil(outcome.error)
        XCTAssertNil(store.requeueRequestedAt, "A failed run must not claim the request")
        XCTAssertEqual(store.requeueRequestedCount, 0)
        XCTAssertEqual(record.meaning, "adj. 快乐的")
        XCTAssertEqual(item.meaning, "快乐")

        shouldFail = false
        let retry = store.requeueAllForUpload()
        XCTAssertTrue(retry.isComplete)
        XCTAssertEqual(retry.requeued, 2)
        XCTAssertEqual(record.meaning, "adj. 快乐的")
        XCTAssertEqual(item.meaning, "快乐")
        XCTAssertGreaterThan(record.cloudTouch, .distantPast)
        XCTAssertEqual(store.requeueRequestedCount, 2)
        XCTAssertNotNil(store.requeueRequestedAt)
        XCTAssertFalse(store.hasExportedSinceRequest, "No export has happened yet")
    }

    func testRequeueOnAnUnreadableStoreWritesNothingAndKeepsNoClaim() throws {
        let defaults = testDefaults()
        let store = RecordStore(inMemory: true, defaults: defaults)
        let record = LookupRecord(text: "happy", kind: .word, language: .english)
        record.meaning = "adj. 快乐的"
        store.context.insert(record)
        try store.context.save()
        store.fetchAllForRequeue = { throw CocoaError(.fileReadCorruptFile) }

        let outcome = store.requeueAllForUpload()

        XCTAssertFalse(outcome.isComplete)
        XCTAssertNil(store.requeueRequestedAt)
        XCTAssertEqual(record.meaning, "adj. 快乐的")
        XCTAssertEqual(record.cloudTouch, .distantPast, "A read failure must not touch any record")
    }

    func testAFailureInALaterBatchLeavesContentUnchangedAndARetryCompletes() throws {
        var call = 0
        var failOnCall = 0
        let defaults = testDefaults()
        let store = RecordStore(inMemory: true, saveContext: { context in
            call += 1
            if call == failOnCall { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        }, defaults: defaults)
        // Two batches of 200: the second save is the first batch's successor, so the run stops there.
        for index in 0..<250 {
            let record = LookupRecord(text: "word\(index)", kind: .word, language: .english)
            record.meaning = "释义 \(index)"
            store.context.insert(record)
        }
        try store.context.save()

        call = 0
        failOnCall = 2
        let outcome = store.requeueAllForUpload()
        XCTAssertFalse(outcome.isComplete)
        XCTAssertNil(store.requeueRequestedAt, "A partial run is not a claim")
        let stored = try store.context.fetch(FetchDescriptor<LookupRecord>())
        XCTAssertEqual(stored.count, 250)
        XCTAssertTrue(stored.allSatisfy { record in
            record.meaning == "释义 " + String(record.text.dropFirst("word".count))
        }, "No record's content may change, not even in the batch that was saved before the failure")
        XCTAssertTrue(stored.contains { $0.cloudTouch > .distantPast }, "The first batch is already dirty")
        XCTAssertTrue(stored.contains { $0.cloudTouch == .distantPast }, "The failed batch is not")

        call = 0
        failOnCall = 0
        let retry = store.requeueAllForUpload()
        XCTAssertTrue(retry.isComplete)
        XCTAssertEqual(retry.requeued, 250)
        XCTAssertEqual(store.requeueRequestedCount, 250)
        XCTAssertTrue(try store.context.fetch(FetchDescriptor<LookupRecord>()).allSatisfy { $0.cloudTouch > .distantPast })
    }

    func testLegitimateTrailingZeroWidthCharactersSurviveRequeue() throws {
        let defaults = testDefaults()
        let store = RecordStore(inMemory: true, defaults: defaults)
        // A real content suffix, not a marker: the private metadata must leave it exactly as it is.
        let original = "adj. 快乐的\u{200B}"
        let record = LookupRecord(text: "happy", kind: .word, language: .english)
        record.meaning = original
        store.context.insert(record)
        let item = VocabularyItem(word: "happy", phonetic: "", meaning: "快乐\u{200C}")
        store.context.insert(item)
        try store.context.save()

        XCTAssertTrue(store.requeueAllForUpload().isComplete)
        XCTAssertEqual(record.meaning, original)
        XCTAssertEqual(item.meaning, "快乐\u{200C}")
    }

    func testExportAfterRequestDoesNotMeanTheWholeBatchFinished() throws {
        let defaults = testDefaults()
        let store = RecordStore(inMemory: true, defaults: defaults)
        store.context.insert(LookupRecord(text: "happy", kind: .word, language: .english))
        try store.context.save()
        XCTAssertTrue(store.requeueAllForUpload().isComplete)
        let requested = try XCTUnwrap(store.requeueRequestedAt)

        // An import after the request is not an export.
        store.applySyncEvent(error: nil, succeeded: true, syncedAt: requested.addingTimeInterval(1), exported: false)
        XCTAssertFalse(store.hasExportedSinceRequest)

        // A later export is only evidence of one export, not of every record in the batch.
        store.applySyncEvent(error: nil, succeeded: true, syncedAt: requested.addingTimeInterval(2), exported: true)
        XCTAssertTrue(store.hasExportedSinceRequest)
    }

    func testRescheduleFailureRollsBackAndKeepsTheReminderAsItWas() throws {
        var shouldFail = false
        let store = RecordStore(inMemory: true, saveContext: { context in
            if shouldFail { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        }, defaults: testDefaults())
        let item = VocabularyItem(word: "happy", phonetic: "", meaning: "快乐")
        store.context.insert(item)
        try store.context.save()
        let original = item.dueAt
        var changes = 0
        store.onVocabularyChange = { changes += 1 }
        let newDate = original.addingTimeInterval(86_400)

        shouldFail = true
        XCTAssertFalse(store.reschedule(item, to: newDate))
        XCTAssertEqual(item.dueAt, original, "A failed save must not move the card")
        XCTAssertNotNil(store.saveError)
        XCTAssertEqual(changes, 0, "The reminder must not be refreshed for an unsaved date")

        shouldFail = false
        XCTAssertTrue(store.reschedule(item, to: newDate))
        XCTAssertEqual(item.dueAt, newDate)
        XCTAssertEqual(changes, 1)
    }

    func testChangeRevisionMovesWithLocalAndImportedChanges() throws {
        let store = RecordStore(inMemory: true, defaults: testDefaults())
        let start = store.changeRevision
        XCTAssertTrue(store.addVocabulary(word: "happy", phonetic: "", meaning: "快乐"))
        XCTAssertEqual(store.changeRevision, start + 1)
        store.applySyncEvent(error: nil, succeeded: true, syncedAt: Date(), exported: false)
        XCTAssertEqual(store.changeRevision, start + 1, "An import event is reported by the caller, not by applySyncEvent")
    }
}

@MainActor
final class TemporaryStoreTests: XCTestCase {
    private func testDefaults() -> UserDefaults {
        UserDefaults(suiteName: "com.blaine.glancedict.tests.\(UUID().uuidString)")!
    }

    /// A synthetic corrupt store on disk: the fallback runs from memory, says so plainly, leaves the
    /// file byte-for-byte alone, and the next launch opens the real store again once it is repaired.
    func testCorruptStoreFallsBackWithoutTouchingItAndReopensAfterRepair() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("GlanceDict.store")
        let garbage = Data("this is not a SQLite store".utf8)
        try garbage.write(to: url)

        let defaults = testDefaults()
        let temporary = RecordStore(defaults: defaults, storeURL: url, syncEnabled: false)
        XCTAssertTrue(temporary.isTemporary)
        XCTAssertNotNil(temporary.storeOpenError)
        XCTAssertTrue(temporary.storeOpenError?.contains("临时模式") == true)
        XCTAssertTrue(temporary.storeOpenError?.contains("不会保存") == true)
        XCTAssertEqual(try Data(contentsOf: url), garbage, "The original file must not be modified")
        XCTAssertNil(defaults.object(forKey: "requeueRequestedAt"),
                     "A temporary store never claims a re-upload")

        // The temporary store is usable, but a re-upload must refuse rather than claim anything.
        let record = LookupRecord(text: "happy", kind: .word, language: .english)
        temporary.context.insert(record)
        XCTAssertNoThrow(try temporary.context.save())
        let outcome = temporary.requeueAllForUpload()
        XCTAssertFalse(outcome.isComplete)
        XCTAssertNil(temporary.requeueRequestedAt)

        // Repair the file (here: remove the garbage) and open the same path again.
        try FileManager.default.removeItem(at: url)
        let reopened = RecordStore(defaults: defaults, storeURL: url, syncEnabled: false)
        XCTAssertFalse(reopened.isTemporary, "A healthy store must open normally after temporary mode")
        XCTAssertNil(reopened.storeOpenError)
        let word = VocabularyItem(word: "glance", phonetic: "", meaning: "一瞥")
        reopened.context.insert(word)
        XCTAssertTrue((try? reopened.context.save()) != nil)
        let stored = try reopened.context.fetch(FetchDescriptor<VocabularyItem>())
        XCTAssertEqual(stored.map(\.word), ["glance"])
    }
}
