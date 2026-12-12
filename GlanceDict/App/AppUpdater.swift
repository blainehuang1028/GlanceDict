import AppKit
import Combine
import Sparkle
import SwiftUI

/// Sparkle handles update checks, downloads and installation. The feed URL and
/// the EdDSA public key live in Info.plist (see project.yml and README).
@MainActor
enum AppUpdater {
    private static let controller = SPUStandardUpdaterController(startingUpdater: false,
                                                                updaterDelegate: nil,
                                                                userDriverDelegate: nil)

    static var canCheckForUpdates: Bool { controller.updater.canCheckForUpdates }

    /// `canCheckForUpdates` is KVO-compliant; views observe it to disable the item.
    static var canCheckForUpdatesPublisher: AnyPublisher<Bool, Never> {
        controller.updater.publisher(for: \.canCheckForUpdates).eraseToAnyPublisher()
    }

    static func start() {
        controller.startUpdater()
    }

    /// A menu-bar app is not the active app when the user picks this from its
    /// menu, so Sparkle's window would open behind everything else.
    static func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}

/// Disabled while Sparkle is already checking, mirroring the standard Cocoa menu item.
@MainActor
struct CheckForUpdatesButton: View {
    @State private var canCheckForUpdates = AppUpdater.canCheckForUpdates

    var body: some View {
        Button("检查更新…") { AppUpdater.checkForUpdates() }
            .disabled(!canCheckForUpdates)
            .onReceive(AppUpdater.canCheckForUpdatesPublisher) { canCheckForUpdates = $0 }
    }
}
