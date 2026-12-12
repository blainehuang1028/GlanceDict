import SwiftUI

struct ReviewDateSheet: View {
    @EnvironmentObject private var store: RecordStore
    let item: VocabularyItem
    let close: () -> Void
    @State private var date: Date
    /// A failed save keeps the sheet open and shows why; the reminder only moves after a real save.
    @State private var error: String?

    init(item: VocabularyItem, close: @escaping () -> Void) {
        self.item = item
        self.close = close
        _date = State(initialValue: max(item.dueAt, Date()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(item.word).appFont(size: 28, serif: true)
            Text("安排下次复习").foregroundStyle(GD.Palette.text2)
            DatePicker("复习时间", selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .appFont(size: 12)
                    .foregroundStyle(GD.Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("取消", action: close).buttonStyle(ActionButtonStyle(variant: .secondary))
                Spacer()
                Button("现在复习") { save(Date()) }.buttonStyle(ActionButtonStyle(variant: .secondary))
                Button("保存时间") { save(date) }.buttonStyle(ActionButtonStyle())
            }
        }.padding(28).frame(width: 450).background(GD.Palette.window)
    }

    private func save(_ newDate: Date) {
        if store.reschedule(item, to: newDate) {
            close()
        } else {
            error = store.saveError ?? "保存失败，请重试。"
        }
    }
}
