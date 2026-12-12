import SwiftUI

/// Settings › 查词方式: double ⌘C, hot keys, the selection icon and the word-or-sentence threshold.
struct InputSettings: View {
    @AppStorage(AppSettings.doubleCopyEnabledKey) private var doubleCopyEnabled = true
    @AppStorage(AppSettings.selectionIconEnabledKey) private var selectionIconEnabled = false
    @AppStorage(AppSettings.maxEnglishWordsKey) private var maxEnglishWords = 3
    @AppStorage(AppSettings.maxChineseCharactersKey) private var maxChineseCharacters = 4

    var body: some View {
        SectionBlock(title: "快捷键") {
            SettingsCard {
                Toggle(isOn: $doubleCopyEnabled) {
                    SettingsLabel(title: "连按两次 ⌘C 查询",
                                  detail: "复制后再按一次 ⌘C，查询剪贴板里的文本。需要“辅助功能”权限。")
                }
                .onChange(of: doubleCopyEnabled) { _, _ in AppCoordinator.shared?.applyInputSettings() }
                ForEach(HotKeyCenter.Action.allCases, id: \.self) { action in
                    RowDivider()
                    SettingsRow(title: action.title) { KeyRecorder(action: action) }
                }
            }
        }
        SectionBlock(title: "划词图标") {
            SettingsCard {
                Toggle(isOn: $selectionIconEnabled) {
                    SettingsLabel(title: "选中文字后显示查询图标",
                                  detail: "用鼠标选中文字后，旁边出现一个小图标，点击即可查询。需要“辅助功能”权限。")
                }
                .onChange(of: selectionIconEnabled) { _, _ in AppCoordinator.shared?.applyInputSettings() }
            }
        }
        SectionBlock(title: "查词还是翻译") {
            SettingsCard {
                SettingsRow(title: "英文不超过 \(maxEnglishWords) 个单词时查词") {
                    Stepper("", value: $maxEnglishWords, in: 1...6).labelsHidden()
                }
                RowDivider()
                SettingsRow(title: "中文不超过 \(maxChineseCharacters) 个字时查词") {
                    Stepper("", value: $maxChineseCharacters, in: 1...8).labelsHidden()
                }
            }
            SettingsFootnote(text: "超过这个长度或带标点的文本会当作句子翻译。浮窗底部可以随时切换。")
        }
    }
}

/// Click, then press the new combination. Esc cancels.
private struct KeyRecorder: View {
    let action: HotKeyCenter.Action
    @State private var combo: KeyCombo
    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var failed: Bool

    init(action: HotKeyCenter.Action) {
        self.action = action
        _combo = State(initialValue: HotKeyCenter.shared.combo(for: action))
        _failed = State(initialValue: HotKeyCenter.shared.failedActions.contains(action))
    }

    var body: some View {
        HStack(spacing: 8) {
            if failed {
                Label("被其他应用占用", systemImage: "exclamationmark.triangle.fill")
                    .appFont(size: 11).foregroundStyle(GD.Palette.text)
            }
            Button(isRecording ? "请按下快捷键…" : combo.displayString) { toggleRecording() }
                .buttonStyle(ActionButtonStyle(variant: isRecording ? .primary : .outline, size: .compact))
                .frame(minWidth: 110, alignment: .trailing)
            if combo != action.defaultCombo {
                Button { save(action.defaultCombo) } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(IconButtonStyle())
                    .help("恢复默认")
                    .accessibilityLabel("恢复默认")
            }
        }
        .onDisappear { stopRecording() }
    }

    private func toggleRecording() {
        if isRecording { stopRecording(); return }
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stopRecording(); return nil } // Esc
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard !modifiers.isEmpty else { NSSound.beep(); return nil }
            save(KeyCombo(keyCode: UInt32(event.keyCode), modifiers: modifiers.rawValue))
            stopRecording()
            return nil
        }
    }

    private func save(_ newCombo: KeyCombo) {
        combo = newCombo
        failed = !HotKeyCenter.shared.setCombo(newCombo, for: action)
    }

    private func stopRecording() {
        isRecording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
