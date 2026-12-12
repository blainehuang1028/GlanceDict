import ServiceManagement
import SwiftUI

/// The settings page's groups, in picker order.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general = "通用"
    case input = "查词方式"
    case permissions = "权限"
    case review = "复习"
    case sources = "词典与同步"

    var id: String { rawValue }
}

/// 设置, a page of the main window: the groups switch in the title row, each shown as outlined cards.
struct SettingsView: View {
    @Binding var pane: SettingsPane
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        PageScaffold(title: "设置") {
            SegmentedPicker(selection: $pane, options: SettingsPane.allCases.map { .init(value: $0, title: $0.rawValue) })
                .fixedSize()
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: GD.Spacing.section) { detail }
                    .id(pane)
                    .transition(Motion.reveal(reducesMotion))
                    .pageColumn()
                SettingsFooter().pageColumn().padding(.top, 36).padding(.bottom, 28)
            }
            .animation(Motion.change(reducesMotion), value: pane)
        }
        .toggleStyle(SettingsToggleStyle())
        .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
    }

    @ViewBuilder
    private var detail: some View {
        switch pane {
        case .general: GeneralSettings()
        case .input: InputSettings()
        case .permissions: PermissionSettings()
        case .review:
            ReviewSettings()
            ReminderSettings()
        case .sources: SourceSettings()
        }
    }
}

/// Made by Blaine · 官网 · © year, quiet at the bottom of every group.
private struct SettingsFooter: View {
    var body: some View {
        HStack(spacing: 6) {
            Link("Made by Blaine", destination: URL(string: "https://heyblaine.com")!)
            Text("·")
            Link("官网", destination: URL(string: "https://glancedict.heyblaine.com")!)
            Text("·")
            Text("© \(String(Calendar.current.component(.year, from: Date())))")
        }
        .appFont(size: 11)
        .foregroundStyle(GD.Palette.text2)
        .tint(GD.Palette.text2)
        .buttonStyle(.link)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Building blocks

/// A settings card: `card` fill, 1 pt `line` border, 12 pt corners. Rows inside separate themselves with `RowDivider`.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 18)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).fill(GD.Palette.card))
            .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(GD.Palette.separator).frame(height: 1) }
}

/// Title and optional explanation on the left, a control on the right.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            SettingsLabel(title: title, detail: detail)
            Spacer(minLength: 0)
            trailing
        }
        .padding(.vertical, 12)
    }
}

struct SettingsLabel: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).appFont(size: 13)
            if let detail {
                Text(detail).appFont(size: 11).foregroundStyle(GD.Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small explanation under a card.
struct SettingsFootnote: View {
    let text: String

    var body: some View {
        Text(text).appFont(size: 11).foregroundStyle(GD.Palette.text3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

/// A row-shaped toggle: its label on the left, a small switch on the right.
struct SettingsToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 16) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: configuration.$isOn).toggleStyle(.switch).controlSize(.small).labelsHidden()
                .tint(GD.Palette.switchOn)
        }
        .padding(.vertical, 12)
        // VoiceOver reads the row as one switch named by its label, not an untitled switch beside some text.
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @AppStorage(AppSettings.fontSizeKey) private var fontSize = AppSettings.defaultFontSize

    var body: some View {
        SettingsCard {
            SettingsRow(title: "GlanceDict") {
                Text(AppSettings.versionLabel).appFont(size: 13).monospacedDigit()
                    .foregroundStyle(GD.Palette.text2).textSelection(.enabled)
            }
            RowDivider()
            SettingsRow(title: "版本更新") { CheckForUpdatesButton() }
            RowDivider()
            SettingsRow(title: "第一次使用的引导") {
                Button("打开使用指南…") { AppCoordinator.shared?.showOnboarding() }
            }
            RowDivider()
            SettingsRow(title: "反馈", detail: "用默认邮件 App 写信给开发者，信里会附上版本和系统信息。") {
                Button("发送反馈…") { FeedbackMail.send() }
            }
        }
        SettingsCard {
            LaunchAtLoginToggle()
            RowDivider()
            DockIconToggle()
        }
        SectionBlock(title: "字体") {
            SettingsCard {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("全局字体大小").appFont(size: 13)
                        Stepper(value: $fontSize, in: AppSettings.fontSizeRange, step: 1) {
                            Text("\(Int(fontSize)) pt").appFont(size: 13).monospacedDigit()
                        }
                        Text("主界面、浮窗和词典正文立即生效，标题和辅助文字按比例调整。")
                            .appFont(size: 11).foregroundStyle(GD.Palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(width: 180, alignment: .leading)
                    FontPreviewCard()
                }
                .padding(.vertical, 16)
            }
        }
    }
}

/// A sample entry that follows the font size as it changes.
private struct FontPreviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("glance").appFont(size: 30, serif: true).tracking(-0.4)
            Text("/ɡlæns/").appFont(size: 13).foregroundStyle(GD.Palette.text2)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                PartOfSpeech(text: "v.", size: 16)
                Text("瞥一眼，扫视".cjkSpaced).appFont(size: 16)
            }
            .padding(.top, 4)
            Text("She took a quick glance at the menu.")
                .appFont(size: 13).foregroundStyle(GD.Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).fill(GD.Palette.window))
        .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("字号预览")
    }
}

struct LaunchAtLoginToggle: View {
    @State private var isEnabled = SMAppService.mainApp.status == .enabled
    @State private var errorMessage: String?

    var body: some View {
        Toggle(isOn: $isEnabled) { SettingsLabel(title: "登录时启动") }
            .onChange(of: isEnabled) { _, enabled in
                guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
                do {
                    if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    errorMessage = nil
                } catch {
                    errorMessage = "无法更改登录启动：\(error.localizedDescription)"
                    isEnabled = SMAppService.mainApp.status == .enabled
                }
            }
        if let errorMessage { Text(errorMessage).appFont(size: 11).foregroundStyle(.red) }
    }
}

struct DockIconToggle: View {
    @AppStorage(AppSettings.showDockIconKey) private var showsDockIcon = true

    var body: some View {
        Toggle(isOn: $showsDockIcon) {
            SettingsLabel(title: "在 Dock 中显示图标", detail: "关掉后只在菜单栏显示。")
        }
        .onChange(of: showsDockIcon) { _, _ in AppCoordinator.shared?.applyDockIcon() }
    }
}
