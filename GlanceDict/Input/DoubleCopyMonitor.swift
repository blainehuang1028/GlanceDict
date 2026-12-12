import AppKit
import Carbon.HIToolbox

/// Observe double-⌘C without AppKit's global keyboard monitor. On the affected macOS
/// session that monitor caused ordinary keys to arrive twice; stopping it recovered input.
final class DoubleCopyMonitor {
    static let intervalSeconds: TimeInterval = 0.4
    static let syntheticEventMarker: Int64 = 0x474C_4E43
    /// Called with the text a verified double ⌘C copied. Only called once per pair, and only when
    /// two independent text snapshots agree or Accessibility confirms the selection, so an empty
    /// selection, an app switch, or another app's write cannot look up unknown clipboard content.
    var onDoubleCopy: ((String) -> Void)?
    /// How long the app gets to finish writing the pasteboard after the second ⌘C before it is checked,
    /// and how many extra checks follow for apps that copy asynchronously.
    var settleDelay: TimeInterval = 0.12
    var settleChecks = 3

    /// Injected by tests so they can drive app switches and pasteboard changes without the real ones.
    var frontmostApplicationPID: () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    var pasteboardChangeCount: () -> Int = { NSPasteboard.general.changeCount }
    var pasteboardString: () -> String? = { NSPasteboard.general.string(forType: .string) }
    /// Accessibility is the second witness: it confirms that the copied text is really the current
    /// selection, including when the first copy landed asynchronously.
    var selectedText: () -> String? = { SelectionReader.selectedTextViaAccessibility() }
    var ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier

    private struct Copy {
        var time: TimeInterval
        var pid: pid_t?
        var changeCount: Int
    }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var firstCopy: Copy?
    /// Bumped whenever a pending check must be abandoned (stop, a disabled tap, a new pair).
    private var generation = 0
    private var pendingCheck: DispatchWorkItem?
    private var pendingCheckID: Int?
    private var nextCheckID = 0
    var isRunning: Bool { tap != nil }

    func start() throws {
        guard tap == nil else { return }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
            options: .listenOnly, eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue,
            callback: { _, type, event, context in
                if let context {
                    let monitor = Unmanaged<DoubleCopyMonitor>.fromOpaque(context).takeUnretainedValue()
                    monitor.observe(type: type, event: event)
                }
                // Never suppress, mutate, or repost keyboard events.
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            throw NSError(domain: "GlanceDict.Input", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "无法启动双击复制查词监听。请在系统设置中检查 GlanceDict 的辅助功能与输入监控权限。"
            ])
        }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)!
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap { CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        firstCopy = nil
        cancelPendingCheck()
    }

    deinit { stop() }

    /// Drops any check scheduled by a previous key pair, so a stopped or replaced monitor cannot fire.
    private func cancelPendingCheck() {
        generation += 1
        pendingCheck?.cancel()
        pendingCheck = nil
        pendingCheckID = nil
    }

    func observe(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            firstCopy = nil
            cancelPendingCheck()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        let modifiers = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard type == .keyDown,
              event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_C),
              modifiers == .maskCommand,
              event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
              event.getIntegerValueField(.eventSourceUserData) != Self.syntheticEventMarker else { return }
        let time = TimeInterval(event.timestamp) / 1_000_000_000
        let pid = frontmostApplicationPID()
        // Keys typed into our own windows (the panel's search field, a result page) are not a
        // selection in another app, and looking them up would loop back into the app.
        guard pid != ownProcessIdentifier else {
            firstCopy = nil
            return
        }
        if let first = firstCopy, first.pid == pid, time >= first.time,
           time - first.time < Self.intervalSeconds {
            firstCopy = nil
            // `first.changeCount` is the pasteboard before either copy landed (some apps copy
            // asynchronously, so it is still the pre-copy value). The text right now is the first
            // copy's result when it already landed; it becomes the witness for the second copy.
            let baseline = first.changeCount
            let firstWrite = pasteboardChangeCount()
            let priorText = firstWrite > baseline ? trimmedPasteboardText() : nil
            let generation = self.generation
            nextCheckID += 1
            let checkID = nextCheckID
            let work = DispatchWorkItem { [weak self] in
                self?.resolveCopy(baseline: baseline, firstWrite: firstWrite, pid: pid, priorText: priorText,
                                  generation: generation, checkID: checkID,
                                  checksLeft: self?.settleChecks ?? 0)
            }
            pendingCheck = work
            pendingCheckID = checkID
            DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: work)
        } else {
            firstCopy = Copy(time: time, pid: pid, changeCount: pasteboardChangeCount())
        }
    }

    /// Fires only for a copy the app can confirm: the pasteboard really changed in the app that is
    /// still frontmost, and either two independent snapshots agree or Accessibility reports the same
    /// selection. Anything else stays unread.
    private func resolveCopy(baseline: Int, firstWrite: Int, pid: pid_t?, priorText: String?, generation: Int,
                             checkID: Int, checksLeft: Int) {
        guard generation == self.generation else { return }
        guard let pid, pid != ownProcessIdentifier, frontmostApplicationPID() == pid else { return }
        guard pasteboardChangeCount() > baseline else {
            guard checksLeft > 0 else { return }
            let work = DispatchWorkItem { [weak self] in
                self?.resolveCopy(baseline: baseline, firstWrite: firstWrite, pid: pid, priorText: priorText,
                                  generation: generation, checkID: checkID, checksLeft: checksLeft - 1)
            }
            pendingCheck = work
            pendingCheckID = checkID
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: work)
            return
        }
        // This run is settled; clear the pointer only if a newer pair has not replaced it.
        if pendingCheckID == checkID {
            pendingCheck = nil
            pendingCheckID = nil
        }
        guard let settled = trimmedPasteboardText() else { return }
        // Two independent reads of the same selection is the cheap, synchronous witness. Only when
        // they disagree (an app whose first copy landed late) is Accessibility asked, so the common
        // case never waits on another app's AX server.
        if pasteboardChangeCount() > firstWrite, priorText == settled {
            onDoubleCopy?(settled)
            return
        }
        let verifiedByAccessibility = selectedText()?.trimmingCharacters(in: .whitespacesAndNewlines) == settled
        guard verifiedByAccessibility else { return }
        onDoubleCopy?(settled)
    }

    private func trimmedPasteboardText() -> String? {
        guard let text = pasteboardString()?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        return text
    }
}
