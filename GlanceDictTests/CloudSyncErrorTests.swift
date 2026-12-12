import CloudKit
import XCTest
@testable import GlanceDict

@MainActor
final class CloudSyncErrorTests: XCTestCase {
    func testPartialFailureExplainsChildError() {
        let error = NSError(domain: CKErrorDomain, code: CKError.partialFailure.rawValue,
                            userInfo: [CKPartialErrorsByItemIDKey: ["record": CKError(.quotaExceeded)]])
        XCTAssertEqual(RecordStore.describeSyncError(error), "iCloud 同步失败：iCloud 空间已满")
    }

    func testCoreDataWrapperExplainsCloudKitError() {
        let error = NSError(domain: NSCocoaErrorDomain, code: 134400,
                            userInfo: [NSUnderlyingErrorKey: CKError(.notAuthenticated)])
        XCTAssertEqual(RecordStore.describeSyncError(error), "iCloud 同步失败：没有登录 iCloud")
    }

    func testPartialFailurePreservesDistinctReasonsWithoutRecordIDs() {
        let error = NSError(domain: CKErrorDomain, code: CKError.partialFailure.rawValue,
                            userInfo: [CKPartialErrorsByItemIDKey: [
                                "private-record-one": CKError(.quotaExceeded),
                                "private-record-two": CKError(.networkFailure),
                                "private-record-three": CKError(.quotaExceeded),
                            ]])
        let result = RecordStore.describeSyncError(error)
        XCTAssertTrue(result.contains("iCloud 空间已满"))
        XCTAssertTrue(result.contains("网络不可用"))
        XCTAssertFalse(result.contains("private-record"))
        XCTAssertEqual(result.components(separatedBy: "iCloud 空间已满").count, 2)
    }

    func testSuccessfulImportClearsSignedOutStatusAndUpdatesLastSync() {
        let store = RecordStore(inMemory: true)
        let error = NSError(domain: NSCocoaErrorDomain, code: 134400)
        store.updateAccountProblem("这台设备没有登录 iCloud，记录只保存在本机")
        store.applySyncEvent(error: error, succeeded: false, syncedAt: nil)
        XCTAssertTrue(store.syncProblem?.contains("没有登录") == true)

        store.updateAccountProblem(nil)
        XCTAssertTrue(store.syncProblem?.contains("没有登录") == true)
        let importedAt = Date(timeIntervalSince1970: 1_000)
        store.applySyncEvent(error: nil, succeeded: true, syncedAt: importedAt)
        XCTAssertNil(store.syncProblem)
        XCTAssertEqual(store.lastSyncedAt, importedAt)
    }

    func testRequeueKeepsContentAndCountsEveryRecord() throws {
        let store = RecordStore(inMemory: true, defaults: UserDefaults(suiteName: "com.blaine.glancedict.tests.\(UUID().uuidString)")!)
        let record = LookupRecord(text: "happy", kind: .word, language: .english)
        record.meaning = "adj. 快乐的"
        store.context.insert(record)
        store.context.insert(VocabularyItem(word: "happy", phonetic: "", meaning: "快乐的"))
        try store.context.save()
        let outcome = store.requeueAllForUpload()
        XCTAssertTrue(outcome.isComplete)
        XCTAssertEqual(outcome.requeued, 2)
        XCTAssertEqual(record.meaning, "adj. 快乐的")
        XCTAssertEqual(store.vocabularyItem(for: "happy")?.meaning, "快乐的")
    }
}
