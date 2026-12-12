import AppKit

/// Centers the traffic lights on the page toolbar, so lights, title and controls share one horizontal axis.
/// AppKit resets the titlebar layout on resize and focus changes, so the alignment is reapplied then.
enum TrafficLightAlignment {
    static func install(on window: NSWindow) {
        let names: [Notification.Name] = [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
                                          NSWindow.didExitFullScreenNotification, NSWindow.didEndLiveResizeNotification]
        for name in names {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { note in
                if let window = note.object as? NSWindow { align(window) }
            }
        }
        if let titlebar = window.standardWindowButton(.closeButton)?.superview {
            titlebar.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: titlebar, queue: .main) { _ in
                align(window)
            }
        }
        align(window)
    }

    private static func align(_ window: NSWindow) {
        let height = GD.Metric.toolbarHeight
        guard let close = window.standardWindowButton(.closeButton),
              let titlebar = close.superview, let container = titlebar.superview else { return }
        container.frame = NSRect(x: container.frame.minX, y: window.frame.height - height,
                                 width: container.frame.width, height: height)
        titlebar.frame = NSRect(x: 0, y: 0, width: container.frame.width, height: height)
        let types: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        for (index, type) in types.enumerated() {
            guard let button = window.standardWindowButton(type) else { continue }
            button.setFrameOrigin(NSPoint(x: GD.Metric.sidebarContentInset + CGFloat(index) * 20,
                                          y: (height - button.frame.height) / 2))
        }
    }
}
