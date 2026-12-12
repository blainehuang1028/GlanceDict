import AppKit
import SwiftUI
import UserNotifications

/// Wires triggers (hot keys, double ⌘C, selection icon, URL scheme) to the lookup panel.
@MainActor
final class AppCoordinator: ObservableObject {
    /// Set once at launch; views reach the coordinator through this.
    private(set) static var shared: AppCoordinator?

    let store: RecordStore
    let service: LookupService
    @Published var librarySection: LibrarySection = .lookup
    @Published var settingsPane: SettingsPane = .general

    let mainLookup: LookupViewModel
    private let panel: LookupPanelController
    private let doubleCopy = DoubleCopyMonitor()
    private let selectionWatcher = SelectionWatcher()
    private let selectionIcon = SelectionIconController()
    private var libraryWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    init() {
        AppSettings.registerDefaults()
        #if DEBUG
        let usesSampleData = !AppDelegate.isRunningTests && DebugSampleData.isEnabled
        store = RecordStore(inMemory: AppDelegate.isRunningTests || usesSampleData)
        if usesSampleData { DebugSampleData.fill(store) }
        // `-sampleAppearance dark` checks the dark palette without switching the whole system.
        if let name = UserDefaults.standard.string(forKey: "sampleAppearance") {
            NSApplication.shared.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
        }
        #else
        store = RecordStore()
        #endif
        ReviewSchedule.startSyncingIntervals()
        service = LookupService()
        mainLookup = LookupViewModel(service: service, store: store)
        panel = LookupPanelController(viewModel: LookupViewModel(service: service, store: store))
        Self.shared = self
        panel.onOpenInMainWindow = { [weak self] text in
            self?.showLibrary(.lookup)
            self?.mainLookup.lookUp(text)
        }
    }

    func start() {
        HotKeyCenter.shared.onAction = { [weak self] action in
            switch action {
            case .lookUpSelection: self?.lookUpSelection()
            case .openInput: self?.panel.show(lookingUp: nil)
            }
        }
        HotKeyCenter.shared.registerAll()

        // The monitor verifies that this pair of ⌘C really copied in the same frontmost app, so the
        // text handed over is this lookup's own, never a stale clipboard or another app's.
        doubleCopy.onDoubleCopy = { [weak self] text in self?.lookUp(text) }
        selectionWatcher.onSelection = { [weak self] text, point in self?.selectionIcon.show(text: text, at: point) }
        selectionWatcher.onMouseDown = { [weak self] in self?.selectionIcon.hide() }
        selectionIcon.onClick = { [weak self] text in self?.lookUp(text) }

        store.onVocabularyChange = { [weak self] in
            guard let self else { return }
            ReviewReminder.reschedule(store)
            mainLookup.refreshVocabularyState()
            panel.viewModel.refreshVocabularyState()
        }
        ReviewReminder.reschedule(store)

        applyDockIcon()
        applyInputSettings()
        watchForAccessibilityGrant()
        if !hasCompletedOnboarding { showOnboarding() } else { showLibrary(.lookup) }
    }

    /// macOS sends no notification when Accessibility is granted, so poll until it is,
    /// wherever the user flips the switch from.
    private func watchForAccessibilityGrant() {
        guard !SelectionReader.hasAccessibilityPermission else { return }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard SelectionReader.hasAccessibilityPermission else { return }
                timer.invalidate()
                self?.applyInputSettings()
            }
        }
    }

    var hasCompletedOnboarding: Bool {
        UserDefaults.standard.integer(forKey: AppSettings.completedOnboardingVersionKey)
            >= AppSettings.currentOnboardingVersion
    }

    /// The Dock icon is on by default: a menu-bar-only app is easy to lose, and macOS 26 may hide
    /// menu bar items when the bar is full.
    func applyDockIcon() {
        let showsDock = UserDefaults.standard.bool(forKey: AppSettings.showDockIconKey)
        NSApp.setActivationPolicy(showsDock ? .regular : .accessory)
    }

    /// Starts a fresh copy of the app and quits this one. Offered when macOS has not yet
    /// passed a just-granted permission to the running process.
    func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.5; /usr/bin/open \"$0\"", path]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    // MARK: Windows

    func showLibrary(_ section: LibrarySection) {
        librarySection = section
        let window = libraryWindow ?? makeWindow(
            title: "GlanceDict", size: NSSize(width: 1200, height: 760), autosaveName: "library",
            style: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            root: LibraryRoot(coordinator: self))
        if libraryWindow == nil {
            // Each page draws its own 56 pt bar under the traffic lights.
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            TrafficLightAlignment.install(on: window)
        }
        libraryWindow = window
        present(window)
    }

    func showOnboarding(at step: OnboardingView.Step = .welcome) {
        if let window = onboardingWindow, !window.isVisible {
            onboardingWindow = nil // Start over at the requested step.
        }
        let window = onboardingWindow ?? makeWindow(
            title: "欢迎使用 GlanceDict", size: NSSize(width: 620, height: 520), autosaveName: nil,
            style: [.titled, .closable, .fullSizeContentView],
            root: OnboardingView(initialStep: step, finish: { [weak self] in self?.finishOnboarding() }))
        if onboardingWindow == nil {
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.center()
        }
        onboardingWindow = window
        present(window)
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(AppSettings.currentOnboardingVersion, forKey: AppSettings.completedOnboardingVersionKey)
        onboardingWindow?.close()
        applyInputSettings()
    }

    #if DEBUG
    private static func snapshot(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    #endif

    private func present(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow<Root: View>(title: String, size: NSSize, autosaveName: String?,
                                        style: NSWindow.StyleMask, root: Root) -> NSWindow {
        let hosting = NSHostingController(rootView: root.appFont())
        // Only the minimum comes from SwiftUI; otherwise the ideal size fights the window's size.
        hosting.sizingOptions = .minSize
        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.styleMask = style
        window.isReleasedWhenClosed = false
        window.setContentSize(size)
        if let autosaveName, !window.setFrameUsingName(autosaveName) { window.center() }
        if let autosaveName { window.setFrameAutosaveName(autosaveName) }
        return window
    }

    /// Starts or stops the monitors to match Settings and granted permissions. Safe to call repeatedly.
    func applyInputSettings() {
        let defaults = UserDefaults.standard
        let isTrusted = SelectionReader.hasAccessibilityPermission
        if defaults.bool(forKey: AppSettings.doubleCopyEnabledKey), isTrusted {
            if !doubleCopy.isRunning {
                do { try doubleCopy.start() }
                catch { NSAlert(error: error).runModal() }
            }
        } else if doubleCopy.isRunning {
            doubleCopy.stop()
        }

        if defaults.bool(forKey: AppSettings.selectionIconEnabledKey), isTrusted {
            if !selectionWatcher.isRunning { selectionWatcher.start() }
        } else if selectionWatcher.isRunning {
            selectionWatcher.stop()
            selectionIcon.hide()
        }
    }

    func lookUp(_ text: String) {
        panel.show(lookingUp: text)
    }

    func showInput() {
        panel.show(lookingUp: nil)
    }

    private func lookUpSelection() {
        guard SelectionReader.hasAccessibilityPermission else {
            showOnboarding(at: .permissions)
            return
        }
        Task {
            switch await SelectionReader.selectedText() {
            case .text(let text):
                lookUp(text)
            case .unverifiedCandidate(let text):
                // The copy may be the user's own fresh clipboard content; show it for an explicit
                // Return instead of querying it behind their back.
                panel.show(prefill: text)
            case nil:
                // Nothing selected: open the input field rather than doing nothing.
                showInput()
            }
        }
    }

    /// glancedict://lookup?q=happy, for Shortcuts, PopClip, Raycast and testing.
    func handle(_ url: URL) {
        #if DEBUG
        // glancedict://library?section=生词本 opens a page, &q=word looks it up there; for checking layouts.
        if url.host == "library" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            showLibrary(LibrarySection(rawValue: items.first { $0.name == "section" }?.value ?? "") ?? .lookup)
            // &pane=复习 picks a settings group.
            if let pane = SettingsPane(rawValue: items.first { $0.name == "pane" }?.value ?? "") { settingsPane = pane }
            if let text = items.first(where: { $0.name == "q" })?.value { mainLookup.lookUp(text) }
            return
        }
        if url.host == "snapshot", let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
           let path = items.first(where: { $0.name == "path" })?.value {
            let target = URL(fileURLWithPath: path)
            switch items.first(where: { $0.name == "window" })?.value {
            case "onboarding": onboardingWindow.map { Self.snapshot($0, to: target) }
            case "library": libraryWindow.map { Self.snapshot($0, to: target) }
            case "sheet": libraryWindow?.attachedSheet.map { Self.snapshot($0, to: target) }
            default: panel.snapshot(to: target)
            }
            return
        }
        #endif
        guard url.scheme == "glancedict",
              let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                  .queryItems?.first(where: { $0.name == "q" })?.value
        else { return }
        lookUp(text)
    }
}

/// Hosts the library in an AppKit window so the Dock icon, onboarding and menu can all open it.
private struct LibraryRoot: View {
    @ObservedObject var coordinator: AppCoordinator

    var body: some View {
        LibraryView(section: $coordinator.librarySection, settingsPane: $coordinator.settingsPane,
                    lookupViewModel: coordinator.mainLookup)
            .environmentObject(coordinator.store)
            .modelContainer(coordinator.store.container)
            .frame(minWidth: 960, maxWidth: .infinity, minHeight: 620, maxHeight: .infinity)
            .background(GD.Palette.window)
            .ignoresSafeArea()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Unit tests load the app as their host; don't grab hot keys or open windows there.
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.isRunningTests else { return }
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated {
            AppUpdater.start()
            AppCoordinator.shared?.start()
        }
    }

    /// Clicking the review reminder opens the review page.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run { AppCoordinator.shared?.showLibrary(.review) }
    }

    /// Show the reminder even while GlanceDict is the active app.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// Clicking the Dock icon, or opening the app again from Finder, shows something useful.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated {
            guard let coordinator = AppCoordinator.shared, !hasVisibleWindows else { return }
            if coordinator.hasCompletedOnboarding { coordinator.showLibrary(.lookup) } else { coordinator.showOnboarding() }
        }
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "查词…", action: #selector(showInput), keyEquivalent: "").target = self
        menu.addItem(withTitle: "复习生词", action: #selector(showReview), keyEquivalent: "").target = self
        return menu
    }

    @objc private func showInput() { MainActor.assumeIsolated { AppCoordinator.shared?.showInput() } }
    @objc private func showReview() { MainActor.assumeIsolated { AppCoordinator.shared?.showLibrary(.review) } }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { urls.forEach { AppCoordinator.shared?.handle($0) } }
    }
}
