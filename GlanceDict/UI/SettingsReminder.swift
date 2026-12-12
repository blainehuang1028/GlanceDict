import SwiftUI

/// Settings › 复习 › 复习提醒: off by default; turning it on asks for notification permission.
struct ReminderSettings: View {
    @EnvironmentObject private var store: RecordStore
    @AppStorage(AppSettings.reviewReminderEnabledKey) private var isEnabled = false
    @AppStorage(AppSettings.reviewReminderMinuteKey) private var minuteOfDay = ReviewReminder.defaultMinuteOfDay
    @State private var isDenied = false
    @State private var errorMessage: String?

    var body: some View {
        SectionBlock(title: "提醒") {
            SettingsCard {
                Toggle(isOn: $isEnabled) {
                    SettingsLabel(title: "复习提醒", detail: "每天到了设定时间，如果有待复习的词，发一条通知。没有就不发。")
                }
                RowDivider()
                SettingsRow(title: "提醒时间") {
                    DatePicker("提醒时间", selection: time, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.field)
                }
                .disabled(!isEnabled)
                .opacity(isEnabled ? 1 : 0.5)
                if isDenied {
                    RowDivider()
                    SettingsRow(title: "通知没有开启",
                                detail: "GlanceDict 不能发通知。请在系统设置的「通知」里允许 GlanceDict，然后回到这里。") {
                        Button("打开系统设置") { ReviewReminder.openSystemNotificationSettings() }
                    }
                }
                if let errorMessage {
                    Text(errorMessage).appFont(size: 11).foregroundStyle(.red).padding(.bottom, 10)
                }
            }
        }
        .task { await refreshDenied() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshDenied() }
        }
        .onChange(of: isEnabled) { _, enabled in
            if enabled { Task { await requestPermission() } } else { ReviewReminder.reschedule(store) }
        }
        .onChange(of: minuteOfDay) { ReviewReminder.reschedule(store) }
    }

    /// The picker edits a Date; only its hour and minute are stored.
    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: Date())!
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            minuteOfDay = parts.hour! * 60 + parts.minute!
        }
    }

    private func requestPermission() async {
        do {
            let isGranted = try await ReviewReminder.requestAuthorization()
            errorMessage = nil
            isDenied = !isGranted
            if !isGranted { isEnabled = false }
        } catch {
            errorMessage = "无法请求通知权限：\(error.localizedDescription)"
            isEnabled = false
        }
        ReviewReminder.reschedule(store)
    }

    private func refreshDenied() async {
        isDenied = await ReviewReminder.authorizationStatus() == .denied
    }
}
