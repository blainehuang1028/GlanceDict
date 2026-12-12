import Foundation

/// Fixed-interval spaced repetition (a Leitner box). Simple on purpose: no ease factors to tune.
enum ReviewSchedule {
    static let defaultIntervalsDays = [1, 2, 4, 7, 15, 30]
    static var intervalsDays: [Int] {
        let saved = UserDefaults.standard.string(forKey: AppSettings.reviewIntervalsKey) ?? ""
        return parseIntervals(saved) ?? defaultIntervalsDays
    }

    /// Keep the schedule increasing and bounded; reject an invalid setting explicitly in the UI.
    static func parseIntervals(_ text: String) -> [Int]? {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let days = parts.compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard days.count == parts.count, (2...12).contains(days.count),
              days.allSatisfy({ (1...365).contains($0) }),
              zip(days, days.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }
        return days
    }

    enum Grade: String, CaseIterable, Identifiable {
        case forgot = "忘了"
        case fuzzy = "模糊"
        case remembered = "记得"

        var id: String { rawValue }
        /// What `ReviewEvent.gradeRaw` stores.
        var storedName: String { String(describing: self) }
    }

    /// Returns the new step and due date.
    /// - remembered: move up one box. fuzzy: stay, see it again tomorrow. forgot: back to box 0, again in 10 minutes.
    static func next(step: Int, grade: Grade, now: Date = Date(), intervals: [Int]? = nil) -> (step: Int, dueAt: Date) {
        let days = intervals ?? intervalsDays
        let step = min(max(0, step), days.count - 1)
        switch grade {
        case .forgot:
            return (0, now.addingTimeInterval(10 * 60))
        case .fuzzy:
            return (step, now.addingTimeInterval(86_400))
        case .remembered:
            let nextStep = min(step + 1, days.count - 1)
            return (nextStep, now.addingTimeInterval(Double(days[step]) * 86_400))
        }
    }
}

// MARK: - Intervals across devices

/// The intervals are shared through iCloud key-value storage, so a second Mac schedules with the same
/// ones. UserDefaults stays the local copy that `intervalsDays` reads.
extension ReviewSchedule {
    private static var cloud: NSUbiquitousKeyValueStore { .default }
    private static var key: String { AppSettings.reviewIntervalsKey }
    /// Decided at launch, like RecordStore's CloudKit sync.
    private static var isSyncing = false

    /// Call once at launch. Takes the intervals saved in iCloud and follows later changes from other devices.
    static func startSyncingIntervals() {
        guard AppSettings.isICloudSyncEnabled else { return }
        isSyncing = true
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: cloud, queue: .main) { _ in adoptCloudIntervals() }
        cloud.synchronize()
        if cloud.string(forKey: key) == nil, let local = UserDefaults.standard.string(forKey: key) {
            // Set on a Mac before intervals synced (1.x): share them.
            cloud.set(local, forKey: key)
        } else {
            adoptCloudIntervals()
        }
    }

    static func saveIntervals(_ days: [Int]) {
        let text = days.map(String.init).joined(separator: ",")
        UserDefaults.standard.set(text, forKey: key)
        if isSyncing { cloud.set(text, forKey: key) }
    }

    private static func adoptCloudIntervals() {
        guard let text = cloud.string(forKey: key), parseIntervals(text) != nil else { return }
        UserDefaults.standard.set(text, forKey: key)
    }
}
