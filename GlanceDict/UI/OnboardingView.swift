import SwiftUI

/// First-launch guide: what the app does, how to trigger it, permissions, and where to find it.
/// Reopen it any time from the menu (使用指南…).
struct OnboardingView: View {
    let finish: () -> Void
    @State private var step: Step
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    init(initialStep: Step = .welcome, finish: @escaping () -> Void) {
        self.finish = finish
        #if DEBUG
        // `-debugOnboardingStep N` opens a given step, for checking each one on its own.
        let debugStep = UserDefaults.standard.string(forKey: "debugOnboardingStep").flatMap { Int($0) }
        _step = State(initialValue: debugStep.flatMap(Step.init(rawValue:)) ?? initialStep)
        #else
        _step = State(initialValue: initialStep)
        #endif
    }

    enum Step: Int, CaseIterable {
        case welcome, permissions, shortcuts, ready
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Text("GLANCE").foregroundStyle(GD.Palette.text)
                Text("DICT").foregroundStyle(GD.Palette.text3)
                Spacer()
                Text("一眼词典").font(.system(size: 11)).foregroundStyle(GD.Palette.text3)
            }
            .font(GD.Typeface.serif(17, weight: .medium))
            .tracking(2)
            .padding(.horizontal, 36)
            .padding(.top, 36)
            Group {
                switch step {
                case .welcome: WelcomeStep()
                case .shortcuts: ShortcutsStep()
                case .permissions: PermissionsStep()
                case .ready: ReadyStep()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 48)
            .padding(.top, 20)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            footer
        }
        .frame(width: 620, height: 520)
        .foregroundStyle(GD.Palette.text)
        .background(GD.Palette.window)
        .tint(GD.Palette.ink)
        .buttonStyle(ActionButtonStyle(variant: .secondary))
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: step)
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 7) {
                ForEach(Step.allCases, id: \.self) { item in
                    Circle()
                        .fill(item == step ? GD.Palette.text : GD.Palette.lineStrong)
                        .frame(width: 7, height: 7)
                }
            }
            Spacer()
            if step != .welcome {
                Button("上一步") { move(by: -1) }
                    .buttonStyle(ActionButtonStyle(variant: .secondary))
            }
            Button(step == .ready ? "开始使用" : "继续") {
                if step == .ready { finish() } else { move(by: 1) }
            }
            .buttonStyle(ActionButtonStyle())
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
    }

    private func move(by offset: Int) {
        step = Step(rawValue: step.rawValue + offset) ?? step
    }
}

// MARK: - Steps

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 14) {
            Text("一眼，就懂。")
                .font(GD.Typeface.serif(36))
                .tracking(2)
            Text("在哪个 App 里都能查词和翻译，查完就走。")
                .appFont(size: 15)
                .foregroundStyle(GD.Palette.text2)
            VStack(alignment: .leading, spacing: 18) {
                FeatureRow(symbol: "character.book.closed", title: "查词",
                           detail: "英中、中英、英英。有道词典为主，macOS 自带的牛津词典和离线词典补充。")
                FeatureRow(symbol: "text.bubble", title: "翻译",
                           detail: "选中一句话就直接翻译，不用切换到别的窗口。")
                FeatureRow(symbol: "clock.arrow.circlepath", title: "记录与复习",
                           detail: "查词历史、查询次数和生词本，可以导出到 Anki。")
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(.top, 18)
        }
    }
}

private struct ShortcutsStep: View {
    @AppStorage(AppSettings.selectionIconEnabledKey) private var selectionIconEnabled = false

    var body: some View {
        VStack(spacing: 10) {
            StepHeader(title: "选择查词方式",
                       subtitle: "在任何 App 里都能用，结果出现在鼠标旁边的小窗里。")
            VStack(spacing: 0) {
                ShortcutRow(keys: ["⌘C", "⌘C"], title: "连按两次复制",
                            detail: "选中文字，快速按两次 ⌘C，查询剪贴板里的内容。")
                Divider().padding(.leading, 16)
                ShortcutRow(keys: [HotKeyCenter.shared.combo(for: .lookUpSelection).displayString],
                            title: "查选中的文字", detail: "读取选中文字；部分 App 会通过模拟复制获取。")
                Divider().padding(.leading, 16)
                ShortcutRow(keys: [HotKeyCenter.shared.combo(for: .openInput).displayString],
                            title: "打开查词框", detail: "手动输入要查的单词或句子。")
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(GD.Palette.chip))
            .padding(.top, 14)
            Toggle("选中文字后显示查询图标", isOn: $selectionIconEnabled)
                .toggleStyle(.switch)
                .onChange(of: selectionIconEnabled) { _ in AppCoordinator.shared?.applyInputSettings() }
                .padding(.top, 4)
            Text("鼠标选中文字后，点击图标查询。需要辅助功能权限；快捷键和图标都可在设置中更改。")
                .appFont(size: 12)
                .foregroundStyle(GD.Palette.text2)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
        }
    }
}

private struct PermissionsStep: View {
    var body: some View {
        VStack(spacing: 10) {
            StepHeader(title: "开启辅助功能权限",
                       subtitle: "让查词快捷键与选中文字配合工作。")
            AccessibilityPermissionRow()
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(GD.Palette.chip))
                .padding(.top, 14)
            VStack(alignment: .leading, spacing: 6) {
                Text("1. 点“授权…”，在弹出的提示里选“打开系统设置”。")
                Text("2. 在“辅助功能”列表里打开 GlanceDict 的开关。")
                Text("3. 回到这里，状态会自动变成“已授权”。")
            }
            .appFont(size: 12)
            .foregroundStyle(GD.Palette.text2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            .padding(.horizontal, 4)
            Text("可稍后授权，先用 \(HotKeyCenter.shared.combo(for: .openInput).displayString) 手动查词。若双击复制提示监听失败，再检查系统的输入监控权限。")
                .appFont(size: 11)
                .foregroundStyle(GD.Palette.text3)
                .padding(.top, 4)
        }
    }
}

private struct ReadyStep: View {
    private static let menuBarSettingsURL = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!

    var body: some View {
        VStack(spacing: 10) {
            StepHeader(title: "在哪里找到它",
                       subtitle: "GlanceDict 在后台运行，不占地方。")
            VStack(alignment: .leading, spacing: 14) {
                    LabeledContent {
                        Image(systemName: "character.book.closed").appFont(size: 15)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("菜单栏图标")
                            Text("打开词库、复习生词和设置。看不到它的话，可能是菜单栏太满或被系统隐藏了。")
                                .appFont(size: 11).foregroundStyle(GD.Palette.text2)
                            Button("打开菜单栏设置…") { NSWorkspace.shared.open(Self.menuBarSettingsURL) }
                                .buttonStyle(.link)
                                .appFont(size: 11)
                        }
                    }
                    Divider()
                    DockIconToggle()
                    Divider()
                    LaunchAtLoginToggle()
            }
            .toggleStyle(.switch)
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 12).fill(GD.Palette.chip))
            .padding(.vertical, 8)
            Button {
                AppCoordinator.shared?.lookUp("glance")
            } label: {
                Label("查一个词试试", systemImage: "sparkle.magnifyingglass")
            }
            .buttonStyle(ActionButtonStyle(variant: .secondary))
        }
    }
}

// MARK: - Pieces

private struct StepHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(GD.Typeface.serif(28))
            Text(subtitle).foregroundStyle(GD.Palette.text2)
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .appFont(size: 22)
                .foregroundStyle(GD.Palette.text2)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(size: 13)
                Text(detail).foregroundStyle(GD.Palette.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ShortcutRow: View {
    let keys: [String]
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(size: 13, weight: .medium)
                Text(detail).appFont(size: 11).foregroundStyle(GD.Palette.text2)
            }
            Spacer()
            HStack(spacing: 4) {
                ForEach(Array(keys.enumerated()), id: \.offset) { _, key in KeyCap(text: key) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .appFont(size: 12, weight: .semibold, design: .rounded)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(GD.Palette.field))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(GD.Palette.line))

    }
}
