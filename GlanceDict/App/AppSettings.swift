import Foundation

/// UserDefaults keys and the values read outside SwiftUI views.
enum AppSettings {
    /// Both values are required bundle metadata, supplied by project.yml at build time.
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as! String }
    static var versionLabel: String { "\(version) (Build \(build))" }

    static let iCloudSyncEnabledKey = "iCloudSyncEnabled"
    static var isICloudSyncEnabled: Bool { UserDefaults.standard.object(forKey: iCloudSyncEnabledKey) as? Bool ?? true }
    static let reviewIntervalsKey = "reviewIntervalsDays"
    static let reviewReminderEnabledKey = "reviewReminderEnabled"
    /// Minutes after local midnight.
    static let reviewReminderMinuteKey = "reviewReminderMinute"

    static let fontSizeKey = "fontSize"
    static let defaultFontSize = 13.0
    static let fontSizeRange = 12.0...22.0

    static let maxEnglishWordsKey = "maxEnglishWords"
    static let maxChineseCharactersKey = "maxChineseCharacters"
    static let doubleCopyEnabledKey = "doubleCopyEnabled"
    static let selectionIconEnabledKey = "selectionIconEnabled"
    static let showDockIconKey = "showDockIcon"
    /// The onboarding version the user last finished. Bump `currentOnboardingVersion` to show it again.
    static let completedOnboardingVersionKey = "completedOnboardingVersion"
    static let currentOnboardingVersion = 1

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            fontSizeKey: defaultFontSize,
            iCloudSyncEnabledKey: true,
            maxEnglishWordsKey: 3,
            maxChineseCharactersKey: 4,
            doubleCopyEnabledKey: true,
            selectionIconEnabledKey: false,
            showDockIconKey: true,
        ])
    }

    static var classifier: QueryClassifier {
        let defaults = UserDefaults.standard
        return QueryClassifier(maxEnglishWords: defaults.integer(forKey: maxEnglishWordsKey),
                               maxChineseCharacters: defaults.integer(forKey: maxChineseCharactersKey))
    }
}
