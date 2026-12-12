import SwiftUI

/// Settings › 权限: one status card for Accessibility.
struct PermissionSettings: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsCard { AccessibilityPermissionRow().padding(.vertical, 14) }
            SettingsFootnote(text: "连按 ⌘C、⌥D 和划词图标都靠这一项权限。")
        }
    }
}

/// The one permission GlanceDict needs, as granted or not granted. Polls once a second, because macOS sends
/// no notification when the user flips the switch, and starts the input monitors as soon as it is granted.
/// Also shown in the onboarding.
struct AccessibilityPermissionRow: View {
    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    @State private var isGranted = SelectionReader.hasAccessibilityPermission
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: isGranted ? "checkmark" : "exclamationmark")
                .appFont(size: 14, weight: .semibold)
                .foregroundStyle(isGranted ? GD.Palette.onInk : GD.Palette.text)
                .frame(width: 32, height: 32)
                .background(Circle().fill(isGranted ? GD.Palette.ink : .clear))
                .overlay(Circle().strokeBorder(isGranted ? .clear : GD.Palette.lineStrong))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("辅助功能").appFont(size: 14, weight: .medium)
                    Text(isGranted ? "已授权" : "未授权")
                        .appFont(size: 11, weight: .semibold)
                        .foregroundStyle(isGranted ? GD.Palette.text2 : GD.Palette.text)
                        .padding(.horizontal, 7).frame(height: 20)
                        .background(Capsule().fill(GD.Palette.chip))
                }
                Text("用来识别连按 ⌘C、读取选中的文字。GlanceDict 只看 ⌘C 和选中的文字，不记录其他按键。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if !isGranted {
                    HStack(spacing: 8) {
                        // Shows the system prompt once and adds GlanceDict to the Accessibility list.
                        Button("授权…") { SelectionReader.requestAccessibilityPermission() }
                            .buttonStyle(ActionButtonStyle(size: .compact))
                        Button("打开系统设置") { NSWorkspace.shared.open(Self.settingsURL) }
                            .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
                        Button("重新启动") { AppCoordinator.shared?.relaunch() }
                            .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
                    }
                    .padding(.top, 6)
                    Text("开关已打开但没生效？点「重新启动」。")
                        .appFont(size: 11).foregroundStyle(GD.Palette.text3)
                }
            }
            Spacer(minLength: 0)
        }
        .onReceive(timer) { _ in
            let granted = SelectionReader.hasAccessibilityPermission
            guard granted != isGranted else { return }
            isGranted = granted
            AppCoordinator.shared?.applyInputSettings()
        }
    }
}
