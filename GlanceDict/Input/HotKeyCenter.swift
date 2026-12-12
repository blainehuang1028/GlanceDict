import AppKit
import Carbon.HIToolbox

/// A key plus modifiers, stored in UserDefaults.
struct KeyCombo: Codable, Equatable {
    var keyCode: UInt32
    /// Cocoa modifier flags (NSEvent.ModifierFlags raw value, device-independent bits only).
    var modifiers: UInt

    var modifierFlags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var carbonModifiers: UInt32 {
        var result: UInt32 = 0
        if modifierFlags.contains(.command) { result |= UInt32(cmdKey) }
        if modifierFlags.contains(.option) { result |= UInt32(optionKey) }
        if modifierFlags.contains(.control) { result |= UInt32(controlKey) }
        if modifierFlags.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    var displayString: String {
        var text = ""
        if modifierFlags.contains(.control) { text += "⌃" }
        if modifierFlags.contains(.option) { text += "⌥" }
        if modifierFlags.contains(.shift) { text += "⇧" }
        if modifierFlags.contains(.command) { text += "⌘" }
        return text + Self.keyName(keyCode)
    }

    static func keyName(_ keyCode: UInt32) -> String {
        let special: [Int: String] = [kVK_Space: "Space", kVK_Return: "↩", kVK_Escape: "⎋", kVK_Tab: "⇥",
                                      kVK_Delete: "⌫", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
                                      kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8"]
        if let name = special[Int(keyCode)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "?" }
        let layout = unsafeBitCast(layoutPointer, to: CFData.self) as Data
        var deadKeys: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layout.withUnsafeBytes { raw in
            UCKeyTranslate(raw.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode),
                           UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, 4, &length, &chars)
        }
        guard status == noErr, length > 0 else { return "?" }
        return String(utf16CodeUnits: chars, count: length).uppercased()
    }

    static let lookUpSelection = KeyCombo(keyCode: UInt32(kVK_ANSI_D), modifiers: NSEvent.ModifierFlags.option.rawValue)
    static let openInput = KeyCombo(keyCode: UInt32(kVK_ANSI_A), modifiers: NSEvent.ModifierFlags.option.rawValue)
}

/// Registers system-wide hot keys with Carbon's RegisterEventHotKey (no permission needed).
final class HotKeyCenter {
    enum Action: UInt32, CaseIterable {
        case lookUpSelection = 1
        case openInput = 2

        var title: String {
            switch self {
            case .lookUpSelection: return "查选中的文本"
            case .openInput: return "打开输入框"
            }
        }

        var defaultsKey: String { "hotKey.\(self)" }
        var defaultCombo: KeyCombo { self == .lookUpSelection ? .lookUpSelection : .openInput }
    }

    static let shared = HotKeyCenter()

    var onAction: ((Action) -> Void)?
    /// Actions whose registration failed (usually another app owns the combo).
    private(set) var failedActions: Set<Action> = []

    private var refs: [Action: EventHotKeyRef] = [:]
    private var handlerInstalled = false

    func combo(for action: Action) -> KeyCombo {
        guard let data = UserDefaults.standard.data(forKey: action.defaultsKey),
              let combo = try? JSONDecoder().decode(KeyCombo.self, from: data)
        else { return action.defaultCombo }
        return combo
    }

    /// Saves and re-registers. Returns false when macOS refused the combo.
    @discardableResult
    func setCombo(_ combo: KeyCombo, for action: Action) -> Bool {
        UserDefaults.standard.set(try? JSONEncoder().encode(combo), forKey: action.defaultsKey)
        return register(action)
    }

    func registerAll() {
        installHandlerIfNeeded()
        Action.allCases.forEach { register($0) }
    }

    @discardableResult
    private func register(_ action: Action) -> Bool {
        if let ref = refs.removeValue(forKey: action) { UnregisterEventHotKey(ref) }
        let combo = combo(for: action)
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x474C_4E43), id: action.rawValue) // "GLNC"
        let status = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, id, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            refs[action] = ref
            failedActions.remove(action)
            return true
        }
        failedActions.insert(action)
        return false
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let action = HotKeyCenter.Action(rawValue: id.id) {
                DispatchQueue.main.async { HotKeyCenter.shared.onAction?(action) }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
