import CryptoKit
import Foundation

/// Successful complete online entries survive relaunches. System dictionaries remain live.
/// Case is significant (US vs us); language and schema version also belong to the key.
actor WordLookupCache {
    /// Bounded so a long career of lookups cannot fill the disk: the least recently written entries go first.
    struct Limits {
        var maxEntries = 300
        var maxBytes = 8 * 1024 * 1024
    }

    /// A word looked up again after this long is refreshed once; a failed refresh keeps the old entry.
    static let defaultMaxAge: TimeInterval = 30 * 24 * 60 * 60

    private let directory: URL
    private let limits: Limits
    /// A request keeps its identity so an old `defer` can never remove a newer request for the same key.
    private struct Pending {
        let requestID: UInt64
        let task: Task<WordEntry?, Error>
    }
    private var pending: [String: Pending] = [:]
    private var nextRequestID: UInt64 = 0
    /// Incremented by `clear()`; a fetch that finishes afterwards may be returned, but must not write.
    private var generation: UInt64 = 0
    init(directory: URL, limits: Limits = Limits()) {
        self.directory = directory
        self.limits = limits
    }

    /// Returns a cached entry when there is one; with `maxAge`, an older entry is refreshed first and is
    /// still returned when that refresh fails (offline, or the service is down).
    func entry(for query: ClassifiedQuery,
               maxAge: TimeInterval? = nil,
               fetch: @escaping () async throws -> WordEntry?) async throws -> WordEntry? {
        let key = Self.key(for: query)
        if let pending = pending[key] { return try await pending.task.value }
        let file = directory.appendingPathComponent(key).appendingPathExtension("json")
        let cached = readEntry(at: file)
        if let cached, maxAge.map({ isFresh(file, maxAge: $0) }) ?? true { return cached }
        let requestID = nextRequestID
        nextRequestID &+= 1
        let generation = self.generation
        let task = Task { () throws -> WordEntry? in
            do {
                guard let entry = try await fetch(), !entry.isEmpty else { return nil }
                // The fetched entry is good even when it cannot be cached. A clear() that arrived while
                // the fetch was running (or a fetch that ignored cancellation) must not write it back.
                guard generation == self.generation, !Task.isCancelled else { return entry }
                if write(entry, to: file) { prune() }
                return entry
            } catch {
                // Offline fallback: an entry we had before, even an old one, beats an error screen.
                if let cached { return cached }
                throw error
            }
        }
        pending[key] = Pending(requestID: requestID, task: task)
        defer {
            // Only remove this request. A newer lookup of the same word may already be pending.
            if pending[key]?.requestID == requestID { pending[key] = nil }
        }
        return try await task.value
    }

    /// Removes every cached word. A fetch that already started may still return its entry to its own
    /// caller, but its result is discarded instead of being written back after the clear.
    func clear() {
        generation &+= 1
        for pending in pending.values { pending.task.cancel() }
        pending.removeAll()
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension == "json" {
            try? fm.removeItem(at: file)
        }
    }

    func diskUsageBytes() -> Int64 {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for file in files where file.pathExtension == "json" {
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    /// Version, language and case are part of the key. The `1` prefix is unchanged, so files written by
    /// earlier builds are still reads.
    static func key(for query: ClassifiedQuery) -> String {
        SHA256.hash(data: Data("1|\(query.language.rawValue)|\(query.text)".utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    private func isFresh(_ file: URL, maxAge: TimeInterval) -> Bool {
        guard let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else {
            return false
        }
        return Date().timeIntervalSince(written) <= maxAge
    }

    private func readEntry(at file: URL) -> WordEntry? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            return try JSONDecoder().decode(WordEntry.self, from: Data(contentsOf: file))
        } catch {
            // A corrupt file would fail every lookup of this word; drop it and fetch fresh.
            NSLog("WordLookupCache: dropping unreadable %@: %@", file.lastPathComponent, "\(error)")
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }

    private func write(_ entry: WordEntry, to file: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(entry).write(to: file, options: .atomic)
            return true
        } catch {
            NSLog("WordLookupCache: cannot write %@: %@", file.lastPathComponent, "\(error)")
            return false
        }
    }

    /// Runs inside the actor, so a prune cannot interleave with a write or with another prune. Writes
    /// are atomic, so a file read while it is being removed is simply a cache miss.
    private func prune() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return }
        var entries: [(url: URL, size: Int, written: Date)] = files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  let size = values.fileSize else { return nil }
            return (url, size, values.contentModificationDate ?? .distantPast)
        }
        var total = entries.reduce(0) { $0 + $1.size }
        guard entries.count > limits.maxEntries || total > limits.maxBytes else { return }
        entries.sort { $0.written < $1.written }
        var count = entries.count
        for entry in entries {
            guard count > limits.maxEntries || total > limits.maxBytes else { break }
            guard (try? fm.removeItem(at: entry.url)) != nil else { continue }
            count -= 1
            total -= entry.size
        }
    }
}
