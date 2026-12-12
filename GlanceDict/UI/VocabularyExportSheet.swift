import SwiftUI
import UniformTypeIdentifiers

/// Vocabulary export, one method per sheet as chosen in the 导出 menu: push the words into an Anki deck through
/// AnkiConnect, save them as TSV for Anki's importer, or send them to flomo as memos. Choosing tags narrows the words
/// to those carrying any of them.
struct VocabularyExportSheet: View {
    enum Method: String, Identifiable {
        case anki, tsv, flomo
        var id: String { rawValue }
        var title: String {
            switch self {
            case .anki: "推送到 Anki"
            case .tsv: "导出 Anki 导入文件"
            case .flomo: "推送到 flomo"
            }
        }
    }

    enum Connection: Equatable { case checking, connected, unreachable }

    let method: Method
    let records: [LookupRecord]
    let vocabulary: [VocabularyItem]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @AppStorage("ankiDeckName") private var deck = "GlanceDict"
    @State private var chosenTags: Set<String> = []
    @State private var connection: Connection = .checking
    @State private var decks: [String] = []
    @State private var isPushing = false
    @State private var pushMessage: String?
    @State private var tsvError: String?
    @State private var flomoEndpoint: URL?
    @State private var isConfirmingFlomo = false
    @State private var flomoSentCount: Int?
    @State private var flomoMessage: String?
    private let client = AnkiConnectClient()

    private var allTags: [String] { VocabularyItem.allTags(in: vocabulary) }
    private var rows: [TSVExporter.WordRow] {
        TSVExporter.vocabularyRows(records: records, vocabulary: vocabulary, tags: chosenTags)
    }
    private var trimmedDeck: String { deck.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(method.title).appFont(size: GD.Dialog.titleSize, serif: true)
            if !allTags.isEmpty { tagPicker }
            Text(chosenTags.isEmpty ? "生词本里的全部生词，共 \(rows.count) 个。" : "带所选标签的生词，共 \(rows.count) 个。")
                .appFont(size: 12).foregroundStyle(GD.Palette.text2)
            switch method {
            case .anki: ankiSettings
            case .tsv: tsvSettings
            case .flomo: flomoSettings
            }
            HStack {
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(ActionButtonStyle(variant: .secondary)).keyboardShortcut(.cancelAction)
                primaryButton
                    .buttonStyle(ActionButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(GD.Dialog.padding)
        .frame(width: GD.Dialog.width)
        .background(GD.Palette.window)
        .animation(Motion.change(reducesMotion), value: connection)
        .animation(Motion.change(reducesMotion), value: pushMessage)
        .animation(Motion.change(reducesMotion), value: flomoMessage)
        .task { if method == .anki { await connect() } }
        .onAppear { if method == .flomo { flomoEndpoint = FlomoKeychain.load() } }
        .alert("推送 \(rows.count) 条 memo 到 flomo？", isPresented: $isConfirmingFlomo) {
            Button("推送") { pushToFlomo() }
            Button("取消", role: .cancel) {}
        } message: {
            Text(flomoConfirmation)
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch method {
        case .anki:
            Button(isPushing ? "正在推送…" : "推送") { push() }
                .disabled(connection != .connected || rows.isEmpty || trimmedDeck.isEmpty || isPushing)
        case .tsv:
            Button("导出…") { exportTSV() }
                .disabled(rows.isEmpty)
        case .flomo:
            if flomoEndpoint == nil {
                Button("去设置") { openFlomoSettings() }
            } else {
                Button(flomoSentCount.map { "正在发送 \($0) / \(rows.count)…" } ?? "推送") { isConfirmingFlomo = true }
                    .disabled(rows.isEmpty || flomoSentCount != nil)
            }
        }
    }

    // MARK: Pieces

    private var tagPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("按标签").appFont(size: 13, weight: .medium)
            FlowLayout(spacing: 6) {
                chip("全部", isOn: chosenTags.isEmpty) { chosenTags = [] }
                ForEach(allTags, id: \.self) { tag in
                    chip(tag, isOn: chosenTags.contains(tag)) {
                        if chosenTags.remove(tag) == nil { chosenTags.insert(tag) }
                    }
                }
            }
        }
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(ActionButtonStyle(variant: isOn ? .primary : .secondary, size: .compact))
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var ankiSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("牌组").appFont(size: 12).foregroundStyle(GD.Palette.text2)
                HStack(spacing: 4) {
                    TextField("牌组名", text: $deck).textFieldStyle(.plain).appFont(size: 13)
                    if !decks.isEmpty {
                        Menu {
                            ForEach(decks, id: \.self) { name in Button(name) { deck = name } }
                        } label: {
                            Image(systemName: "chevron.down").appFont(size: 10, weight: .semibold)
                                .foregroundStyle(GD.Palette.text2)
                        }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                        .help("选择已有牌组")
                        .accessibilityLabel("选择已有牌组")
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .frame(minHeight: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(GD.Palette.field))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(GD.Palette.line))
            }
            connectionStatus
            if let pushMessage {
                Text(pushMessage).appFont(size: 12).foregroundStyle(GD.Palette.text)
                    .transition(Motion.reveal(reducesMotion))
            }
        }
        .settingsBox()
    }

    @ViewBuilder
    private var connectionStatus: some View {
        switch connection {
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("正在连接 Anki…").appFont(size: 12).foregroundStyle(GD.Palette.text2)
            }
        case .connected:
            Text("已连接 Anki。用「Basic / 问答题」笔记类型，正面是单词，背面是释义；牌组里已有的单词会跳过。")
                .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        case .unreachable:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(AnkiConnectClient.Failure.unreachable.errorDescription ?? "", systemImage: "exclamationmark.triangle")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Button("重试") { Task { await connect() } }
                    .buttonStyle(ActionButtonStyle(variant: .outline, size: .compact))
            }
        }
    }

    private var tsvSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("在 Anki 里用「文件 › 导入」读取。含单词、音标、释义、例句等 \(TSVExporter.wordFields.count) 列，标签会进 Anki 的标签。")
                .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            if let tsvError {
                Label(tsvError, systemImage: "exclamationmark.triangle")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsBox()
    }

    private var flomoSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let flomoEndpoint {
                Text("每个词一条 memo：单词、音标、中文释义，加上 #\(FlomoClient.appTag) 和这个词的标签。发到 \(FlomoClient.maskedEndpoint(flomoEndpoint))。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if let flomoMessage {
                    Text(flomoMessage).appFont(size: 12).foregroundStyle(GD.Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(Motion.reveal(reducesMotion))
                }
            } else {
                Text("还没有填写 flomo API 地址。需要 flomo PRO 会员，在「设置 › 词典与同步」里填写。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsBox()
    }

    private var flomoConfirmation: String {
        var text = "每个词发一条，按顺序发送，遇到失败就停下。flomo 不会去重，重复推送会生成重复的 memo。"
        if rows.count > FlomoClient.largeBatchCount {
            text += "\n\n一次超过 \(FlomoClient.largeBatchCount) 条，可能触发 flomo 的调用次数限制，中途失败时可以稍后用标签分批再推。"
        }
        return text
    }

    // MARK: Actions

    private func connect() async {
        connection = .checking
        do {
            decks = try await client.deckNames()
            connection = .connected
        } catch {
            connection = .unreachable
        }
    }

    private func push() {
        let rows = rows
        let deck = trimmedDeck
        isPushing = true
        pushMessage = nil
        Task {
            defer { isPushing = false }
            do {
                let result = try await client.push(rows, toDeck: deck)
                pushMessage = "已添加 \(result.added) 个到「\(deck)」"
                    + (result.skippedDuplicates > 0 ? "，跳过 \(result.skippedDuplicates) 个重复" : "")
                    + (result.failed > 0 ? "，\(result.failed) 个添加失败" : "") + "。"
                if !decks.contains(deck) { decks = (try? await client.deckNames()) ?? decks }
            } catch AnkiConnectClient.Failure.unreachable {
                connection = .unreachable
            } catch {
                pushMessage = "推送失败：\(error.localizedDescription)"
            }
        }
    }

    private func pushToFlomo() {
        guard let endpoint = flomoEndpoint else { return }
        let rows = rows
        flomoSentCount = 0
        flomoMessage = nil
        Task {
            let outcome = await FlomoClient().push(rows, to: endpoint) { flomoSentCount = $0 }
            flomoSentCount = nil
            if let failure = outcome.failure {
                flomoMessage = "已成功发送 \(outcome.sent) 条。\(failure)\n剩下的 \(rows.count - outcome.sent) 条没有发送。"
            } else {
                flomoMessage = "已发送 \(outcome.sent) 条到 flomo。"
            }
        }
    }

    private func openFlomoSettings() {
        dismiss()
        AppCoordinator.shared?.settingsPane = .sources
        AppCoordinator.shared?.showLibrary(.settings)
    }

    private func exportTSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "tsv") ?? .plainText]
        panel.nameFieldStringValue = "GlanceDict 生词 \(TSVExporter.timestamp(Date()).prefix(10)).tsv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try TSVExporter.wordsTSV(rows).write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            dismiss()
        } catch {
            tsvError = "导出失败：\(error.localizedDescription)"
        }
    }
}

private extension View {
    /// The grey box holding the chosen method's settings.
    func settingsBox() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(GD.Palette.chip))
    }
}
