import CloudKit
import CoreData
import Security
import Foundation
import SwiftData

/// Owns the SwiftData container and every write to it.
@MainActor
final class RecordStore: ObservableObject {
    static let cloudKitContainerID = "iCloud.com.blaine.glancedict"
    /// Repeat lookups of the same text within this window count once.
    static let dedupeWindowSeconds: TimeInterval = 60

    let container: ModelContainer
    let isSyncEnabledAtLaunch: Bool
    /// True when the real store could not be opened and the app is running from memory instead.
    /// Writes appear to work but are gone when the app quits, so the UI has to say so persistently.
    private(set) var isTemporary = false
    /// Why the store opened in memory; shown until the app is relaunched, never auto-dismissed.
    @Published private(set) var storeOpenError: String?
    /// Why iCloud sync is off, shown in Settings. nil means CloudKit is configured.
    var syncProblem: String? { setupProblem ?? accountProblem ?? syncEventProblem }
    private var setupProblem: String?
    @Published private var accountProblem: String?
    @Published private var syncEventProblem: String?
    private var accountCheck = 0
    private var isMirroringToCloudKit = false
    private var syncObserver: NSObjectProtocol?
    private let saveContext: (ModelContext) throws -> Void
    /// Last failed save or read, shown as a banner in the library window.
    @Published private(set) var saveError: String?
    /// The end of the last successful CloudKit import or export, kept across launches.
    @Published private(set) var lastSyncedAt: Date?
    private static let lastSyncedAtKey = "lastSyncedAt"
    var context: ModelContext { container.mainContext }
    /// Called after due dates may have changed: a word added or removed, graded or rescheduled here, or changes
    /// imported from iCloud. The review reminder recomputes its next time from it, and both lookup views
    /// refresh their bookmark state.
    var onVocabularyChange: (() -> Void)?
    /// Bumped by every `onVocabularyChange`, for views that fetch their own counts instead of holding a
    /// full `@Query`. Local edits and iCloud imports both move it.
    @Published private(set) var changeRevision = 0

    /// Injected in tests so a run does not read or write the real app's preferences.
    private let defaults: UserDefaults

    init(inMemory: Bool = false, saveContext: @escaping (ModelContext) throws -> Void = { try $0.save() },
         defaults: UserDefaults = .standard, storeURL: URL? = nil, syncEnabled: Bool? = nil) {
        self.saveContext = saveContext
        self.defaults = defaults
        lastSyncedAt = defaults.object(forKey: Self.lastSyncedAtKey) as? Date
        isSyncEnabledAtLaunch = !inMemory && (syncEnabled ?? AppSettings.isICloudSyncEnabled)
        let schema = Schema([LookupRecord.self, VocabularyItem.self, ReviewEvent.self])
        if inMemory {
            container = try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            return
        }
        // A test can point at a synthetic store; the app always uses its own file.
        let fileURL: URL
        do {
            fileURL = try storeURL ?? Self.storeURL()
        } catch {
            let fallback = Self.openTemporaryStore(schema: schema, error: error)
            container = fallback.container
            isTemporary = true
            storeOpenError = fallback.message
            return
        }
        if !isSyncEnabledAtLaunch {
            do {
                let local = ModelConfiguration(schema: schema, url: fileURL, cloudKitDatabase: .none)
                container = try ModelContainer(for: schema, configurations: local)
            } catch {
                let fallback = Self.openTemporaryStore(schema: schema, error: error)
                container = fallback.container
                isTemporary = true
                storeOpenError = fallback.message
            }
            return
        }
        do {
            // CloudKit traps (not throws) when the signature lacks the iCloud entitlement, so check first.
            guard Self.hasICloudEntitlement else {
                throw CocoaError(.featureUnsupported, userInfo: [
                    NSLocalizedDescriptionKey: "这个版本的签名没有 iCloud 权限（需要用开发者描述文件签名）",
                ])
            }
            let cloud = ModelConfiguration(schema: schema, url: fileURL,
                                           cloudKitDatabase: .private(Self.cloudKitContainerID))
            container = try ModelContainer(for: schema, configurations: cloud)
            isMirroringToCloudKit = true
        } catch {
            // Keep the app usable with a local store, and say plainly that sync is off and why.
            setupProblem = "iCloud 同步未启用：\(error.localizedDescription)"
            do {
                let local = ModelConfiguration(schema: schema, url: fileURL, cloudKitDatabase: .none)
                container = try ModelContainer(for: schema, configurations: local)
            } catch {
                let fallback = Self.openTemporaryStore(schema: schema, error: error)
                container = fallback.container
                isTemporary = true
                storeOpenError = fallback.message
            }
        }
        guard isMirroringToCloudKit else { return }
        Task { await checkICloudAccount() }
        observeSyncEvents()
    }

    /// Opens an in-memory store when the file on disk cannot be opened, leaving the original file exactly
    /// where it is for a later repair or restore. The message stays until the app is relaunched.
    static func openTemporaryStore(schema: Schema, error: Error) -> (container: ModelContainer, message: String) {
        let message = "本地数据库暂时无法打开（\(error.localizedDescription)）。现在是临时模式：可以看到已有内容，但本次修改不会保存，退出后也不会保留。原数据库文件没有改动。"
        do {
            let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return (try ModelContainer(for: schema, configurations: configuration), message)
        } catch {
            fatalError("无法创建临时数据库：\(error)")
        }
    }

    deinit {
        if let syncObserver { NotificationCenter.default.removeObserver(syncObserver) }
    }


    /// SwiftData mirrors through NSPersistentCloudKitContainer, which reports each import/export here.
    /// Without this a rejected container or quota error would fail silently.
    private func observeSyncEvents() {
        syncObserver = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event,
                  event.endDate != nil else { return }
            MainActor.assumeIsolated {
                self?.applySyncEvent(error: event.error, succeeded: event.succeeded,
                                     syncedAt: event.type == .setup ? nil : event.endDate)
                if event.succeeded, event.type == .import { self?.notifyVocabularyChange() }
            }
        }
    }

    func applySyncEvent(error: Error?, succeeded: Bool, syncedAt: Date?) {
        if let error {
            syncEventProblem = Self.describeSyncError(error)
        } else if succeeded {
            syncEventProblem = nil
            guard let syncedAt else { return }
            accountCheck += 1
            accountProblem = nil
            lastSyncedAt = syncedAt
            if isMirroringToCloudKit { defaults.set(syncedAt, forKey: Self.lastSyncedAtKey) }
        }
    }

    static func describeSyncError(_ error: Error) -> String {
        describeSyncError(error, depth: 0)
    }

    private static func describeSyncError(_ error: Error, depth: Int) -> String {
        let failure = error as NSError
        // CloudKit wraps per-record failures; Core Data can add an underlying error.
        // Bound traversal because NSError userInfo can contain cyclic error graphs.
        if depth < 4 {
            if let partials = failure.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: Error],
               !partials.isEmpty {
                let reasons = Set(partials.values.map { describeSyncError($0, depth: depth + 1) })
                return reasons.sorted().joined(separator: "；")
            }
            if let underlying = failure.userInfo[NSUnderlyingErrorKey] as? Error {
                return describeSyncError(underlying, depth: depth + 1)
            }
        }
        // NSPersistentCloudKitContainer reports a signed-out device as 134400 rather than a CKError.
        if failure.domain == NSCocoaErrorDomain, failure.code == 134400 {
            return "这台设备没有登录 iCloud，记录只保存在本机"
        }
        let code = (error as? CKError)?.code
        switch code {
        case .badContainer?: return "iCloud 同步失败：CloudKit 容器 \(cloudKitContainerID) 不存在或未关联到这个 App"
        case .notAuthenticated?: return "iCloud 同步失败：没有登录 iCloud"
        case .quotaExceeded?: return "iCloud 同步失败：iCloud 空间已满"
        case .networkUnavailable?, .networkFailure?: return "iCloud 同步失败：网络不可用，恢复后会重试"
        default: return "iCloud 同步失败：\(error.localizedDescription)"
        }
    }

    /// ~/Library/Application Support/GlanceDict/GlanceDict.store. SwiftData's default
    /// (Application Support/default.store) is shared by every unsandboxed app that keeps it.
    static func storeURL() throws -> URL {
        let folder = URL.applicationSupportDirectory.appending(path: "GlanceDict", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "GlanceDict.store")
    }

    static var hasICloudEntitlement: Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil),
              let containers = value as? [String]
        else { return false }
        return containers.contains(cloudKitContainerID)
    }


    func checkICloudAccount() async {
        guard isMirroringToCloudKit else { return }
        accountCheck += 1
        let check = accountCheck
        let problem: String?
        do {
            switch try await CKContainer(identifier: Self.cloudKitContainerID).accountStatus() {
            case .available: problem = nil
            case .noAccount: problem = "这台设备没有登录 iCloud，记录只保存在本机"
            case .restricted: problem = "iCloud 被限制使用，记录只保存在本机"
            case .temporarilyUnavailable: problem = "iCloud 暂时不可用，恢复后会自动同步"
            default: problem = "无法确认 iCloud 状态，记录只保存在本机"
            }
        } catch {
            problem = "iCloud 状态检查失败：\(error.localizedDescription)"
        }
        guard check == accountCheck else { return }
        updateAccountProblem(problem)
    }

    func updateAccountProblem(_ problem: String?) {
        accountProblem = problem
    }

    // MARK: Lookups

    /// Saves a lookup unless the same text was recorded within the dedupe window.
    @discardableResult
    func record(_ result: LookupResult, now: Date = Date()) -> LookupRecord? {
        guard !Task.isCancelled else { return nil }
        let text = result.query.text
        let cutoff = now.addingTimeInterval(-Self.dedupeWindowSeconds)
        let recent = FetchDescriptor<LookupRecord>(predicate: #Predicate { $0.text == text && $0.date > cutoff })
        if (try? context.fetchCount(recent)) ?? 0 > 0 { return nil }

        let record = LookupRecord(text: text, kind: result.query.kind, language: result.query.language, date: now)
        record.meaning = result.meaning
        record.phonetic = result.phonetic
        if let word = result.word {
            record.englishDefinition = word.englishDefinition ?? ""
            record.example = word.examples.first.map { "\($0.source) \($0.translation)" } ?? ""
            record.forms = Self.describeForms(word)
        }
        context.insert(record)
        guard saveOrRollback() else { return nil }
        // A new history row changes the home page's recent words; the reminder is unaffected.
        changeRevision += 1
        return record
    }

    func lookupCount(for text: String) -> Int {
        let descriptor = FetchDescriptor<LookupRecord>(predicate: #Predicate { $0.text == text })
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    @discardableResult
    func delete(_ record: LookupRecord) -> Bool { delete([record]) }

    func deleteLookup(id: PersistentIdentifier) -> Bool {
        var matches = FetchDescriptor<LookupRecord>(predicate: #Predicate { $0.persistentModelID == id })
        matches.fetchLimit = 1
        do {
            guard let record = try context.fetch(matches).first else { return true }
            return delete(record)
        } catch {
            saveError = "无法读取历史：\(error.localizedDescription)"
            return false
        }
    }

    /// Deletes in one save; CloudKit mirrors the deletions to other devices.
    @discardableResult
    func delete(_ records: [LookupRecord]) -> Bool {
        records.forEach(context.delete)
        return saveOrRollback()
    }

    // MARK: Vocabulary

    func vocabularyItem(for word: String) -> VocabularyItem? {
        try? vocabularyItemThrowing(for: word)
    }

    /// Throws when the book cannot be read, so a caller that decides a write from it can tell
    /// "no such word" from "could not look". `vocabularyItem(for:)` flattens that for display.
    private func vocabularyItemThrowing(for word: String) throws -> VocabularyItem? {
        var exact = FetchDescriptor<VocabularyItem>(predicate: #Predicate { $0.word == word })
        exact.fetchLimit = 1
        if let hit = try context.fetch(exact).first { return hit }

        let lowered = word.lowercased()
        if lowered != word {
            var loweredQuery = FetchDescriptor<VocabularyItem>(predicate: #Predicate { $0.word == lowered })
            loweredQuery.fetchLimit = 1
            if let hit = try context.fetch(loweredQuery).first { return hit }
        }

        return try context.fetch(FetchDescriptor<VocabularyItem>())
            .first { $0.word.lowercased() == lowered }
    }

    /// The whole book, or nil when the read failed. A caller that changes every item must not treat
    /// a failed read as an empty book: it would report success while changing nothing.
    private func vocabularyItems() -> [VocabularyItem]? {
        do {
            return try context.fetch(FetchDescriptor<VocabularyItem>())
        } catch {
            reportReadFailure(error, what: "生词本")
            return nil
        }
    }

    /// A failed read is shown in the same banner as a failed save. Both mean the store could not be
    /// used, and neither may be hidden behind an empty result.
    private func reportReadFailure(_ error: Error, what: String) {
        saveError = "无法读取\(what)：\(error.localizedDescription)"
    }

    /// Adds the word unless it is already there.
    @discardableResult
    func addVocabulary(word: String, phonetic: String, meaning: String, now: Date = Date()) -> Bool {
        do {
            guard try vocabularyItemThrowing(for: word) == nil else { return true }
        } catch {
            reportReadFailure(error, what: "生词本")
            return false
        }
        context.insert(VocabularyItem(word: word, phonetic: phonetic, meaning: meaning, now: now))
        return saveVocabularyChange()
    }

    func fillMissingVocabularyMeaning(from result: LookupResult) {
        guard result.query.kind == .word, let item = vocabularyItem(for: result.query.text),
              item.meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !result.meaning.isEmpty else { return }
        item.meaning = result.meaning
        if item.phonetic.isEmpty { item.phonetic = result.phonetic }
        _ = saveVocabularyChange()
    }

    @discardableResult
    func removeVocabulary(word: String) -> Bool {
        do {
            guard let existing = try vocabularyItemThrowing(for: word) else { return true }
            context.delete(existing)
            return saveVocabularyChange()
        } catch {
            reportReadFailure(error, what: "生词本")
            return false
        }
    }

    private func saveVocabularyChange() -> Bool {
        guard saveOrRollback() else { return false }
        notifyVocabularyChange()
        return true
    }

    private func notifyVocabularyChange() {
        changeRevision += 1
        onVocabularyChange?()
    }

    /// The dictionary example from the newest lookup of this word, shown on the review card.
    func dictionaryExample(for word: String) -> String? {
        var exact = FetchDescriptor<LookupRecord>(predicate: #Predicate { $0.text == word && $0.example != "" },
                                                  sortBy: [SortDescriptor(\.date, order: .reverse)])
        exact.fetchLimit = 1
        if let hit = (try? context.fetch(exact))?.first?.example { return hit }

        let lowered = word.lowercased()
        if lowered != word {
            var loweredQuery = FetchDescriptor<LookupRecord>(predicate: #Predicate { $0.text == lowered && $0.example != "" },
                                                             sortBy: [SortDescriptor(\.date, order: .reverse)])
            loweredQuery.fetchLimit = 1
            if let hit = (try? context.fetch(loweredQuery))?.first?.example { return hit }
        }

        let candidates = FetchDescriptor<LookupRecord>(
            predicate: #Predicate { $0.example != "" },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return ((try? context.fetch(candidates)) ?? [])
            .first { $0.text.caseInsensitiveCompare(word) == .orderedSame }?.example
    }

    @discardableResult
    func setTags(_ tags: [String], for item: VocabularyItem) -> Bool {
        item.tags = tags
        return saveOrRollback()
    }

    /// Renames a tag on every word. A name already used by another tag merges the two, keeping one copy per word
    /// and the new spelling. Returns the cleaned name only after the change is saved.
    @discardableResult
    func renameTag(_ tag: String, to newName: String) -> String? {
        guard let name = VocabularyItem.normalizedTags([newName]).first else { return nil }
        guard let items = vocabularyItems() else { return nil }
        for item in items {
            let renamed = item.tags.map { VocabularyItem.isSameTag($0, tag) || VocabularyItem.isSameTag($0, name) ? name : $0 }
            if renamed != item.tags { item.tags = renamed }
        }
        return saveOrRollback() ? name : nil
    }

    /// Takes a tag off every word; the words stay.
    @discardableResult
    func removeTag(_ tag: String) -> Bool {
        guard let items = vocabularyItems() else { return false }
        for item in items where item.hasTag(tag) {
            item.tags = item.tags.filter { !VocabularyItem.isSameTag($0, tag) }
        }
        return saveOrRollback()
    }


    /// Returns false, with the card left unchanged, when the save fails.
    @discardableResult
    func grade(_ item: VocabularyItem, _ grade: ReviewSchedule.Grade, now: Date = Date()) -> Bool {
        let next = ReviewSchedule.next(step: item.step, grade: grade, now: now)
        item.step = next.step
        item.dueAt = next.dueAt
        item.reviewCount += 1
        item.lastReviewedAt = now
        context.insert(ReviewEvent(word: item.word, date: now, grade: grade))
        return saveVocabularyChange()
    }

    /// Returns false, with the card left unchanged, when the save fails.
    @discardableResult
    func reschedule(_ item: VocabularyItem, to date: Date) -> Bool {
        item.dueAt = date
        guard save() else {
            context.rollback()
            return false
        }
        // Only a saved date may move the reminder and the due counts.
        notifyVocabularyChange()
        return true
    }

    func dueVocabulary(now: Date = Date()) -> [VocabularyItem] {
        let descriptor = FetchDescriptor<VocabularyItem>(predicate: #Predicate { $0.dueAt <= now },
                                                         sortBy: [SortDescriptor(\.dueAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    /// The due count without loading every vocabulary item; views call this instead of filtering a
    /// full `@Query` on each redraw.
    func dueVocabularyCount(now: Date = Date()) -> Int {
        let descriptor = FetchDescriptor<VocabularyItem>(predicate: #Predicate { $0.dueAt <= now })
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    /// The newest distinct word lookups, newest first. Sentences are filtered in the store predicate,
    /// and the history is read in small batches until `limit` distinct words are found or it really
    /// ends. There is no fixed scan cap: 400 repeated lookups at the top must not hide the words below.
    func recentWordLookups(limit: Int = 6, batchSize: Int = 40) -> [LookupRecord] {
        guard limit > 0, batchSize > 0 else { return [] }
        let kindRaw = QueryKind.word.rawValue
        var seen = Set<String>()
        var words: [LookupRecord] = []
        var offset = 0
        while words.count < limit {
            var descriptor = FetchDescriptor<LookupRecord>(
                predicate: #Predicate { $0.kindRaw == kindRaw },
                sortBy: [SortDescriptor(\.date, order: .reverse)])
            descriptor.fetchOffset = offset
            descriptor.fetchLimit = batchSize
            guard let batch = try? context.fetch(descriptor), !batch.isEmpty else { break }
            offset += batch.count
            for record in batch {
                if seen.insert(record.text.lowercased()).inserted {
                    words.append(record)
                    if words.count == limit { break }
                }
            }
            if batch.count < batchSize { break }
        }
        return words
    }

    /// Two Macs can add the same word before syncing. Keeps the oldest copy and merges the others into it:
    /// tags are united, the later review state wins, review counts add up, and empty text fields are filled.
    func removeDuplicateVocabulary() {
        let all = (try? context.fetch(FetchDescriptor<VocabularyItem>(sortBy: [SortDescriptor(\.addedAt)]))) ?? []
        var kept: [String: VocabularyItem] = [:]
        var removedAny = false
        for item in all {
            guard let keeper = kept[item.word.lowercased()] else {
                kept[item.word.lowercased()] = item
                continue
            }
            keeper.tags = keeper.tags + item.tags
            if (item.lastReviewedAt ?? .distantPast) > (keeper.lastReviewedAt ?? .distantPast) {
                keeper.step = item.step
                keeper.dueAt = item.dueAt
                keeper.lastReviewedAt = item.lastReviewedAt
            }
            keeper.reviewCount += item.reviewCount
            if keeper.phonetic.isEmpty { keeper.phonetic = item.phonetic }
            if keeper.meaning.isEmpty { keeper.meaning = item.meaning }
            context.delete(item)
            removedAny = true
        }
        if removedAny { _ = saveVocabularyChange() }
    }

    private func saveOrRollback() -> Bool {
        guard save() else {
            context.rollback()
            return false
        }
        return true
    }

    @discardableResult
    private func save() -> Bool {
        do {
            try saveContext(context)
            saveError = nil
            return true
        } catch {
            saveError = "保存失败：\(error.localizedDescription)"
            return false
        }
    }

    // MARK: Formatting

    nonisolated static func describe(_ sense: WordEntry.Sense) -> String {
        sense.formatted
    }

    static func describeForms(_ word: WordEntry) -> String {
        let inflections = word.forms.map { "\($0.name) \($0.value)" }
        let related = word.relatedGroups.map { group in
            "\(group.partOfSpeech) " + group.words.map(\.text).joined(separator: ", ")
        }
        return (inflections + related).joined(separator: "；")
    }
}
