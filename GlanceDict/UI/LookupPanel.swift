import AppKit
import Combine
import SwiftUI

/// State behind the floating lookup panel.
@MainActor
final class LookupViewModel: ObservableObject {
    @Published var inputText = ""
    @Published private(set) var result: LookupResult?
    @Published private(set) var savedMeaning: String?
    @Published var vocabularySaveError: String?
    @Published private(set) var isLoading = false
    @Published private(set) var lookupCount = 0
    @Published private(set) var isInVocabulary = false
    @Published var isPinned = false
    /// Bumped to ask the search field to take focus (⌥A).
    @Published private(set) var focusRequest = 0

    let service: LookupService
    let store: RecordStore
    private var currentTask: Task<Void, Never>?

    init(service: LookupService, store: RecordStore) {
        self.service = service
        self.store = store
    }

    func clear() {
        currentTask?.cancel()
        inputText = ""
        result = nil
        savedMeaning = nil
        isLoading = false
        focusRequest += 1
    }

    func cancelPendingLookup() {
        guard isLoading else { return }
        currentTask?.cancel()
        isLoading = false
        currentTask = nil
        savedMeaning = nil
    }

    func requestFocus() { focusRequest += 1 }

    /// Shows a copied text the source could not confirm, without starting a lookup. The user
    /// presses Return to accept it; nothing leaves the machine before that.
    func prefill(_ text: String) {
        currentTask?.cancel()
        currentTask = nil
        result = nil
        savedMeaning = nil
        isLoading = false
        inputText = text
        focusRequest += 1
    }

    func submitInput() { lookUp(inputText) }

    func lookUp(_ record: LookupRecord) {
        guard let language = QueryLanguage(rawValue: record.languageRaw) else {
            lookUp(record.text, forcing: record.kind, savedMeaning: record.meaning)
            return
        }
        lookUp(ClassifiedQuery(text: record.text, kind: record.kind, language: language), savedMeaning: record.meaning)
    }

    func lookUp(_ text: String, forcing kind: QueryKind? = nil, savedMeaning: String? = nil) {
        guard var query = AppSettings.classifier.classify(text) else { return }
        if let kind { query = ClassifiedQuery(text: query.text, kind: kind, language: query.language) }
        lookUp(query, savedMeaning: savedMeaning)
    }

    private func lookUp(_ query: ClassifiedQuery, savedMeaning: String?) {
        let meaning = savedMeaning?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.savedMeaning = meaning?.isEmpty == false ? meaning : nil
        if self.savedMeaning != nil { result = nil }
        inputText = query.text
        isLoading = true
        currentTask?.cancel()
        currentTask = Task {
            guard let result = try? await service.lookUp(query, offlineEntry: service.offlineEntry(for: query)),
                  !Task.isCancelled else { return }
            store.fillMissingVocabularyMeaning(from: result)
            store.record(result)
            if !result.meaning.isEmpty { self.savedMeaning = nil }
            self.result = result
            lookupCount = store.lookupCount(for: query.text)
            isInVocabulary = store.vocabularyItem(for: query.text) != nil
            isLoading = false
        }
    }

    /// Re-run the current text as the other kind (word ↔ sentence).
    func toggleKind() {
        guard let query = result?.query else { return }
        lookUp(query.text, forcing: query.kind == .word ? .sentence : .word)
    }

    var canToggleVocabulary: Bool {
        guard !isLoading, let result, result.query.kind == .word else { return false }
        return isInVocabulary || !result.meaning.isEmpty
    }

    func toggleVocabulary() {
        guard canToggleVocabulary, let result else { return }
        // Act on what the button shows; the other view model may have changed the store since.
        let saved: Bool
        if isInVocabulary {
            saved = store.removeVocabulary(word: result.query.text)
        } else {
            guard !result.meaning.isEmpty else { return }
            saved = store.addVocabulary(word: result.query.text, phonetic: result.phonetic, meaning: result.meaning)
        }
        if saved {
            refreshVocabularyState()
        } else {
            vocabularySaveError = store.saveError
        }
    }

    /// Re-reads whether the current word is saved, after the other lookup view changed the word list.
    func refreshVocabularyState() {
        guard let result else { return }
        isInVocabulary = store.vocabularyItem(for: result.query.text) != nil
    }
}

/// A floating, non-activating panel: it can take keyboard focus for the search field without
/// pulling the frontmost app out of focus, like Spotlight.
final class LookupPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

@MainActor
final class LookupPanelController: NSObject, NSWindowDelegate {
    static let defaultWidth = GD.Metric.panelWidth
    static let minWidth: CGFloat = 380
    /// The panel grows with its content between these heights, then scrolls.
    static let minHeight: CGFloat = 320
    static let maxHeight = GD.Metric.panelMaxHeight
    /// Renamed from lookupPanelCardWidth so the redesign starts at the design's 380 pt.
    private static let widthKey = "lookupPanelWidth"

    let viewModel: LookupViewModel
    /// 在主窗口打开: the coordinator shows the library and looks the text up there.
    var onOpenInMainWindow: ((String) -> Void)?
    private lazy var panel: LookupPanel = makePanel()
    /// 固定 keeps the panel above other windows; unpinned it sits at the normal level.
    private var pinLevelSubscription: AnyCancellable?

    init(viewModel: LookupViewModel) {
        self.viewModel = viewModel
    }

    var isVisible: Bool { panel.isVisible }

    func show(lookingUp text: String?) {
        if let text { viewModel.lookUp(text) } else { viewModel.clear() }
        present()
    }

    /// Shows a text whose copy could not be attributed, in the search field but not submitted.
    /// The user confirms it with Return; nothing is queried or sent automatically.
    func show(prefill text: String) {
        viewModel.prefill(text)
        present()
    }

    private func present() {
        if !panel.isVisible || !viewModel.isPinned { position() }
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    /// Closing always unpins, so the next lookup opens next to the pointer again.
    func hide() {
        viewModel.cancelPendingLookup()
        viewModel.isPinned = false
        panel.orderOut(nil)
    }

    /// Resizes to fit the content, keeping the top edge where it is.
    func fitHeight(_ idealHeight: CGFloat) {
        guard !panel.inLiveResize, let visible = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let height = min(max(idealHeight.rounded(.up), Self.minHeight), Self.maxHeight, visible.height)
        var frame = panel.frame
        guard abs(frame.height - height) >= 1 else { return }
        frame.origin.y += frame.height - height
        frame.size.height = height
        frame.origin.y = max(frame.origin.y, visible.minY)
        panel.setFrame(frame, display: true)
    }

    #if DEBUG
    /// Debug builds only: draws the panel's content into a PNG (used to check layout without screen recording).
    func snapshot(to url: URL) {
        guard let view = panel.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    #endif

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        NSSize(width: max(Self.minWidth, frameSize.width), height: max(Self.minHeight, frameSize.height))
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        UserDefaults.standard.set(Double(panel.frame.width), forKey: Self.widthKey)
    }

    private func makePanel() -> LookupPanel {
        let savedWidth = UserDefaults.standard.double(forKey: Self.widthKey)
        let width = savedWidth >= Self.minWidth ? savedWidth : Self.defaultWidth
        // A standard titled window with its title bar hidden, so macOS draws the corners, edge and
        // shadow exactly as for any other window and keeps it below the menu bar when dragged.
        let panel = LookupPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: 420),
                                styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel, .resizable],
                                backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        // Only the operation bar drags the window; selecting text in the result must not.
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: Self.minWidth, height: Self.minHeight)
        panel.contentMinSize = NSSize(width: Self.minWidth, height: Self.minHeight)
        panel.delegate = self
        // Clicking elsewhere never closes the panel (only Esc or ✕ do); unpinned, it simply
        // falls behind the app you click into.
        pinLevelSubscription = viewModel.$isPinned.sink { [weak panel] isPinned in
            panel?.level = isPinned ? .floating : .normal
        }
        panel.onCancel = { [weak self] in self?.hide() }
        let view = LookupView(viewModel: viewModel,
                              close: { [weak self] in self?.hide() },
                              openInMainWindow: { [weak self] text in
                                  self?.hide()
                                  self?.onOpenInMainWindow?(text)
                              },
                              fitHeight: { [weak self] in self?.fitHeight($0) })
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        // Solid, like the design: the SwiftUI view paints GD.Palette.window edge to edge.
        panel.contentView = hosting
        return panel
    }

    /// Below-right of the pointer, kept inside the screen that contains the pointer.
    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        var origin = NSPoint(x: mouse.x + 12, y: mouse.y - size.height - 12)
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        panel.setFrameOrigin(origin)
    }
}

/// Tiny icon shown next to a fresh mouse selection when the auto-icon mode is on.
@MainActor
final class SelectionIconController {
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?
    var onClick: ((String) -> Void)?

    func show(text: String, at point: NSPoint) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let button = SelectionIconButton { [weak self] in
            self?.hide()
            self?.onClick?(text)
        }
        panel.contentView = NSHostingView(rootView: button)
        panel.setFrameOrigin(NSPoint(x: point.x + 8, y: point.y - 36))
        panel.orderFrontRegardless()
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    func hide() {
        hideTask?.cancel()
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 30, height: 30),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }
}

private struct SelectionIconButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "character.book.closed.fill")
                .appFont(size: 13, weight: .semibold)
                .foregroundStyle(GD.Palette.onInk)
                .frame(width: 26, height: 26)
                .background(Circle().fill(GD.Palette.ink))
        }
        .buttonStyle(.plain)
        .frame(width: 30, height: 30)
        .help("用 GlanceDict 查询")
    }
}
