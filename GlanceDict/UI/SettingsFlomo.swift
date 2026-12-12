import SwiftUI

/// Settings › 词典与同步 › flomo: paste the personal API address, kept in the keychain and shown masked.
struct FlomoSettings: View {
    @State private var endpoint = FlomoKeychain.load()
    @State private var draft = ""
    @State private var errorMessage: String?

    var body: some View {
        SectionBlock(title: "flomo") {
            SettingsCard {
                SettingsRow(title: "flomo API",
                            detail: "生词本导出时可以推送到 flomo，每个词一条 memo。需要 flomo PRO 会员，地址在 flomo 菜单「API 及第三方工具」里，相当于密码，不要告诉别人。") {
                    if let endpoint {
                        Text(FlomoClient.maskedEndpoint(endpoint)).appFont(size: 12)
                            .foregroundStyle(GD.Palette.text2)
                        Button("移除") { remove() }
                    } else {
                        TextField("粘贴 flomo API 地址", text: $draft)
                            .textFieldStyle(.plain).appFont(size: 12)
                            .onSubmit(save)
                            .padding(.horizontal, 9)
                            .frame(width: 240, height: 26)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(GD.Palette.field))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(GD.Palette.line))
                        Button("保存", action: save).disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle").appFont(size: 11).foregroundStyle(GD.Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 12)
                }
            }
        }
    }

    private func save() {
        do {
            let url = try FlomoClient.validatedEndpoint(draft)
            try FlomoKeychain.save(url)
            endpoint = url
            draft = ""
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func remove() {
        do {
            try FlomoKeychain.remove()
            endpoint = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
