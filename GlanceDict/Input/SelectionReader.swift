import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

/// Gets the text currently selected in the frontmost app.
/// First asks the Accessibility API and reads our own views through their responder chain, so neither
/// touches the user's clipboard. Apps that expose no selection get a simulated ⌘C; its result is only
/// queried when Accessibility confirms the same text, otherwise the clipboard is left alone and the
/// caller has to ask the user before anything is sent to the network.
enum SelectionReader {
    /// The outcome of a selection read.
    enum Read: Equatable {
        /// The frontmost app confirms this is its current selection.
        case text(String)
        /// A copy landed, but its source could not be confirmed. It may be the user's own fresh copy,
        /// so the caller must not query it without an explicit confirmation and must not restore over it.
        case unverifiedCandidate(String)
    }

    /// A string larger than this is not read back: converting it would block the main thread, and the
    /// lookup would reject it anyway.
    static let maximumCopiedTextBytes = 64 * 1024
    /// Types whose data is small enough to copy back faithfully. AppKit has no API that reports a
    /// pasteboard type's size without reading it, so an unknown type (an image, a PDF, an RTFD bundle,
    /// a promised file such as `com.apple.pasteboard.promised-file-url`, a vendor payload) makes the
    /// clipboard unrestorable and is refused from its declared type, before any of its data is
    /// materialised. That is also how a large image or file drop is skipped without first reading it
    /// to compare a byte count.
    static let restorableTypes: Set<NSPasteboard.PasteboardType> = [
        .string, .rtf, .html, .tabularText, .multipleTextSelection, .URL, .fileURL,
    ]

    /// A plain-text representation written under any other uniform type is still safe to copy; a
    /// binary type that merely has a similar name is not.
    static func isRestorable(_ type: NSPasteboard.PasteboardType) -> Bool {
        restorableTypes.contains(type) || UTType(type.rawValue)?.conforms(to: .text) == true
    }

    private actor CopyGate {
        private var isBusy = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func acquire() async {
            if !isBusy {
                isBusy = true
                return
            }
            await withCheckedContinuation { waiters.append($0) }
        }

        func release() {
            if waiters.isEmpty { isBusy = false } else { waiters.removeFirst().resume() }
        }
    }

    /// One simulated ⌘C at a time: two in flight would restore each other's temporary pasteboard and
    /// could return the wrong text.
    private static let copyGate = CopyGate()

    static var hasAccessibilityPermission: Bool { AXIsProcessTrusted() }

    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Accessibility only, no pasteboard side effects. Used by the auto-icon watcher.
    static func selectedTextViaAccessibility() -> String? {
        // The frontmost app, not the system-wide element: the non-activating lookup panel can hold key focus
        // while another app is frontmost, and its search field must not be read as the selection.
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let frontmost = AXUIElementCreateApplication(pid)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(frontmost, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused
        else { return nil }
        var selected: CFTypeRef?
        // swiftlint:disable:next force_cast
        guard AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXSelectedTextAttribute as CFString, &selected) == .success,
              let text = selected as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return text
    }

    /// Reads the selection in our own windows without writing the general pasteboard.
    /// NSTextView exposes its range directly; any responder that implements
    /// `writeSelectionToPasteboard:types:` (NSTextView, WKWebView) gets a private pasteboard that is
    /// released again.
    @MainActor
    static func selectedTextInApp(in window: NSWindow) async -> String? {
        guard let first = window.firstResponder else { return nil }
        if let textView = first as? NSTextView, let text = selectedText(of: textView) { return text }
        // SwiftUI's selectable text and WebKit hide the text view behind an ancestor.
        var responder: NSResponder? = first
        while let current = responder {
            if let textView = current as? NSTextView, let text = selectedText(of: textView) { return text }
            if current.responds(to: writeSelectionSelector) {
                let scratch = NSPasteboard(name: NSPasteboard.Name("com.blaine.glancedict.selection.\(UUID().uuidString)"))
                defer { scratch.releaseGlobally() }
                scratch.clearContents()
                _ = current.perform(writeSelectionSelector, with: scratch,
                                    with: [NSPasteboard.PasteboardType.string.rawValue])
                if let text = copiedText(from: scratch) { return text }
            }
            responder = current.nextResponder
        }
        return nil
    }

    /// The normal path for another app: Accessibility first, a simulated copy only as a fallback.
    @MainActor
    static func selectedText() async -> Read? {
        if let text = selectedTextViaAccessibility() { return .text(text) }
        return await selectedTextViaCopy()
    }

    @MainActor
    static func selectedTextViaCopy(pasteboard: NSPasteboard = .general,
                                    verify: @escaping () -> String? = { SelectionReader.selectedTextViaAccessibility() },
                                    frontmostPID: @escaping () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier },
                                    postCopy: @escaping () -> Void = postCommandC) async -> Read? {
        await copyGate.acquire()
        let text = await copiedText(whileHolding: pasteboard, verify: verify,
                                    frontmostPID: frontmostPID, postCopy: postCopy)
        await copyGate.release()
        return text
    }

    /// Copies the clipboard into fresh items that a later restore can write back. `NSPasteboardItem`
    /// objects read from a pasteboard stay associated with it, so they cannot be written to it again.
    /// Returns nil when the contents cannot be put back faithfully: a type this code cannot read
    /// cheaply (images, files, promised types, vendor payloads) or more data than `byteLimit`.
    static func snapshot(_ pasteboard: NSPasteboard, byteLimit: Int = 8 * 1024 * 1024) -> [NSPasteboardItem]? {
        guard let items = pasteboard.pasteboardItems else {
            return pasteboard.changeCount == 0 ? [] : nil
        }
        var total = 0
        var copies: [NSPasteboardItem] = []
        for item in items {
            // Check the declared types first: reading an image or file payload just to reject it would
            // defeat the cap below.
            guard item.types.allSatisfy({ isRestorable($0) }) else { return nil }
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                total += data.count
                guard total <= byteLimit else { return nil }
                copy.setData(data, forType: type)
            }
            copies.append(copy)
        }
        return copies
    }

    /// Puts the previous contents back only while the pasteboard still holds what the simulated copy wrote.
    /// A newer copy from the user or another app wins over this restore.
    @MainActor
    @discardableResult
    static func restore(_ saved: [NSPasteboardItem], to pasteboard: NSPasteboard, ifChangeCount expected: Int) -> Bool {
        guard pasteboard.changeCount == expected else { return false }
        pasteboard.clearContents()
        guard !saved.isEmpty else { return true }
        guard pasteboard.writeObjects(saved) else {
            NSLog("SelectionReader: could not restore %d pasteboard items", saved.count)
            return false
        }
        return true
    }

    /// Reads the copied string with a size cap, so a huge selection cannot be materialised.
    static func copiedText(from pasteboard: NSPasteboard) -> String? {
        guard let data = pasteboard.data(forType: .string), data.count <= maximumCopiedTextBytes,
              let string = String(data: data, encoding: .utf8)
        else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @MainActor
    private static func copiedText(whileHolding pasteboard: NSPasteboard,
                                   verify: () -> String?,
                                   frontmostPID: () -> pid_t?,
                                   postCopy: () -> Void) async -> Read? {
        guard let saved = snapshot(pasteboard) else { return nil }
        let before = pasteboard.changeCount
        let pidBefore = frontmostPID()
        postCopy()
        // WebKit completes copy asynchronously; native text views usually finish immediately.
        for _ in 0..<10 where pasteboard.changeCount == before {
            try? await Task.sleep(for: .milliseconds(30))
        }
        // Nothing was written: there is no selection, and the clipboard still belongs to its owner.
        guard pasteboard.changeCount != before else { return nil }
        let writtenByCopy = pasteboard.changeCount
        // A changed frontmost app means the write may belong to the new app; leave it alone.
        guard frontmostPID() == pidBefore else { return nil }
        // A non-text or oversized write is not a lookup; restoring over it could destroy the user's own copy.
        guard let candidate = copiedText(from: pasteboard) else { return nil }
        // changeCount and an unchanged PID do not prove who wrote. Only Accessibility confirming the
        // same selection turns the write into ours; then the old clipboard can safely go back.
        if verify()?.trimmingCharacters(in: .whitespacesAndNewlines) == candidate {
            restore(saved, to: pasteboard, ifChangeCount: writtenByCopy)
            return .text(candidate)
        }
        // Ambiguous: the user (or another app) may have copied during the wait. Never restore over it
        // and never query it automatically; the caller asks for confirmation.
        return .unverifiedCandidate(candidate)
    }

    private static func selectedText(of textView: NSTextView) -> String? {
        let range = textView.selectedRange()
        guard range.length > 0, range.location != NSNotFound,
              let textRange = Range(range, in: textView.string)
        else { return nil }
        let text = String(textView.string[textRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// `NSTextView` and `WKWebView` both implement `writeSelectionToPasteboard:types:`.
    private static let writeSelectionSelector = NSSelectorFromString("writeSelectionToPasteboard:types:")

    private static func postCommandC() {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.userData = DoubleCopyMonitor.syntheticEventMarker
        let keyCode = CGKeyCode(kVK_ANSI_C)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
