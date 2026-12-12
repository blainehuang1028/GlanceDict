import AppKit
import SwiftData
import UserNotifications

/// The daily review notification. Only the next one is ever pending: a one-off calendar trigger at the first
/// reminder time with a word due by then, recomputed at launch, after a grade, add, remove, reschedule or iCloud
/// import, when the setting changes, and just after each reminder time. A day with nothing due gets no notification
/// because it is never scheduled.
@MainActor
enum ReviewReminder {
    static let requestID = "reviewReminder"
    static let defaultMinuteOfDay = 9 * 60
    private static var refreshTimer: Timer?

    /// The first reminder time after `now` by which at least one word is due, and how many are due then.
    nonisolated static func next(after now: Date, minuteOfDay: Int, dueDates: [Date],
                                 calendar: Calendar = .current) -> (date: Date, dueCount: Int)? {
        guard let earliestDue = dueDates.min() else { return nil }
        let time = DateComponents(hour: minuteOfDay / 60, minute: minuteOfDay % 60)
        // A word due exactly at a reminder time counts for that reminder, hence the second earlier.
        let from = max(now, earliestDue.addingTimeInterval(-1))
        guard let date = calendar.nextDate(after: from, matching: time, matchingPolicy: .nextTime) else { return nil }
        return (date, dueDates.filter { $0 <= date }.count)
    }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: AppSettings.reviewReminderEnabledKey) }
    static var minuteOfDay: Int {
        UserDefaults.standard.object(forKey: AppSettings.reviewReminderMinuteKey) as? Int ?? defaultMinuteOfDay
    }

    static func reschedule(_ store: RecordStore) {
        let center = UNUserNotificationCenter.current()
        refreshTimer?.invalidate()
        refreshTimer = nil
        let dueDates = ((try? store.context.fetch(FetchDescriptor<VocabularyItem>())) ?? []).map(\.dueAt)
        guard isEnabled, let next = next(after: Date(), minuteOfDay: minuteOfDay, dueDates: dueDates) else {
            center.removePendingNotificationRequests(withIdentifiers: [requestID])
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "该复习了"
        content.body = "有 \(next.dueCount) 个词待复习。"
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: next.date)
        let request = UNNotificationRequest(identifier: requestID, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
        center.add(request) { error in
            if let error { NSLog("GlanceDict: 无法安排复习提醒：\(error.localizedDescription)") }
        }
        // Once this one is delivered, line up the next. A minute late so it never replaces the request before
        // it fires; after sleep the timer fires later still, which is fine.
        refreshTimer = Timer.scheduledTimer(withTimeInterval: next.date.timeIntervalSinceNow + 60, repeats: false) { [weak store] _ in
            MainActor.assumeIsolated { if let store { reschedule(store) } }
        }
    }

    /// Asks for permission the first time the reminder is turned on. Returns false when the user or the system
    /// refused; the settings row then explains how to allow it.
    static func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func openSystemNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? "com.blaine.glancedict"
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!)
    }
}
