import AppKit

/// Optional mode: when the user finishes selecting text with the mouse, show a small icon next to
/// the pointer; clicking it looks the selection up. Needs the Accessibility permission.
final class SelectionWatcher {
    /// Called with the selected text and the screen point where the mouse was released.
    var onSelection: ((String, NSPoint) -> Void)?
    var onMouseDown: (() -> Void)?

    private var monitors: [Any] = []
    private var mouseDownLocation: NSPoint = .zero

    var isRunning: Bool { !monitors.isEmpty }

    func start() {
        guard monitors.isEmpty else { return }
        if let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in
            self?.mouseDownLocation = NSEvent.mouseLocation
            self?.onMouseDown?()
        }) { monitors.append(down) }

        if let up = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] event in
            self?.handleMouseUp(clickCount: event.clickCount)
        }) { monitors.append(up) }

        // Global monitors explicitly exclude this app. Keep native text selection intact by
        // returning every local event, and ignore the lookup icon's own mouse events.
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp], handler: { [weak self] event in
            guard event.window?.level != .popUpMenu else { return event }
            if event.type == .leftMouseDown {
                self?.mouseDownLocation = NSEvent.mouseLocation
                self?.onMouseDown?()
            } else {
                self?.handleMouseUp(clickCount: event.clickCount, window: event.window)
            }
            return event
        }) { monitors.append(local) }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func handleMouseUp(clickCount: Int, window: NSWindow? = nil) {
        let location = NSEvent.mouseLocation
        let dragged = hypot(location.x - mouseDownLocation.x, location.y - mouseDownLocation.y) > 6
        // A drag or a double/triple click usually means a selection was made.
        guard dragged || clickCount >= 2 else { return }
        // Let the app update its selection before reading it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            Task { @MainActor [weak self] in
                let text: String?
                if let window {
                    text = await SelectionReader.selectedTextInApp(in: window)
                } else {
                    text = SelectionReader.selectedTextViaAccessibility()
                }
                guard let text else { return }
                self?.onSelection?(text, location)
            }
        }
    }
}
