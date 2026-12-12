import SwiftData
import SwiftUI

@main
struct GlanceDictApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var coordinator = AppCoordinator()

    var body: some Scene {
        MenuBarExtra("GlanceDict", systemImage: "character.book.closed") {
            MenuContent()
                .environmentObject(coordinator)
                .modelContainer(coordinator.store.container)
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { coordinator.showLibrary(.settings) }
                    .keyboardShortcut(",")
            }
            CommandGroup(after: .appInfo) {
                Button("使用指南…") { coordinator.showOnboarding() }
            }
            // Replaces the default help item, which only says help isn't available.
            CommandGroup(replacing: .help) {
                Button("发送反馈…") { FeedbackMail.send() }
            }
            CommandGroup(replacing: .newItem) {
                Button("查词…") { coordinator.showInput() }
                Button("打开主窗口") { coordinator.showLibrary(.lookup) }
                    .keyboardShortcut("l")
                Button("复习生词") { coordinator.showLibrary(.review) }
                    .keyboardShortcut("r")
            }
        }
    }
}

private struct MenuContent: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @Query private var vocabulary: [VocabularyItem]

    var body: some View {
        Text("GlanceDict \(AppSettings.versionLabel)")
        Divider()
        Button("查词…") { coordinator.showInput() }
            .keyboardShortcut("a", modifiers: .option)
        Divider()
        Button("打开主窗口") { coordinator.showLibrary(.lookup) }
        Button(dueCount > 0 ? "复习生词（\(dueCount) 个待复习）" : "复习生词") { coordinator.showLibrary(.review) }
        Divider()
        Button("设置…") { coordinator.showLibrary(.settings) }
            .keyboardShortcut(",")
        Button("使用指南…") { coordinator.showOnboarding() }
        Button("发送反馈…") { FeedbackMail.send() }
        CheckForUpdatesButton()
        Button("退出 GlanceDict") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var dueCount: Int { vocabulary.filter { $0.dueAt <= Date() }.count }
}
