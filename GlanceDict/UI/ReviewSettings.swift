import SwiftUI

/// Settings › 复习: the review intervals, in a card.
struct ReviewSettings: View {
    @State private var intervals = ReviewSchedule.intervalsDays.map(String.init).joined(separator: ", ")
    @State private var message: String?
    @State private var isInvalid = false

    var body: some View {
        VStack(alignment: .leading, spacing: GD.Spacing.section) {
            VStack(alignment: .leading, spacing: GD.Spacing.small) {
                Text("复习间隔").appFont(size: 20, serif: true)
                Text("按遗忘曲线的思路，从短间隔开始，记住后逐步拉长。")
                    .appFont(size: 13).foregroundStyle(GD.Palette.text2)
            }
            VStack(alignment: .leading, spacing: GD.Spacing.row) {
                Text("间隔天数").appFont(size: 13, weight: .medium)
                TextField("例如 1, 2, 4, 7, 15, 30", text: $intervals)
                    .textFieldStyle(.plain).appFont(size: 15).monospacedDigit()
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius).fill(GD.Palette.field))
                    .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius).strokeBorder(GD.Palette.line))
                    .accessibilityLabel("间隔天数")
                Text("用英文逗号分隔 2–12 个递增整数，每项 1–365 天。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text3)
                Text("忘记了：10 分钟后重试 · 有点模糊：明天再看\n修改间隔只影响下次评分，已有的复习日期保持不变。开启 iCloud 同步时，这组间隔随 iCloud 同步。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2).lineSpacing(4)
                if let message {
                    Label(message, systemImage: isInvalid ? "exclamationmark.circle" : "checkmark.circle")
                        .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            Rectangle().fill(GD.Palette.separator).frame(height: 1)
            HStack(spacing: GD.Spacing.small) {
                Button("恢复默认") {
                    intervals = ReviewSchedule.defaultIntervalsDays.map(String.init).joined(separator: ", ")
                    save()
                }.buttonStyle(ActionButtonStyle(variant: .outline))
                Spacer()
                Button("保存间隔", action: save).buttonStyle(ActionButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(GD.Palette.text)
        .background(GD.Palette.card, in: RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
    }

    private func save() {
        guard let days = ReviewSchedule.parseIntervals(intervals) else {
            isInvalid = true
            message = "请输入递增的整数天数。"
            return
        }
        ReviewSchedule.saveIntervals(days)
        isInvalid = false
        message = "已保存，将用于后续评分。"
    }
}
