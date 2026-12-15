import AVFoundation
import SwiftUI

/// A lookup's result: dictionary entry, translation and system dictionaries. Shared by the
/// floating panel and the main window; `idle` is shown before anything has been looked up.
struct LookupResultView<Idle: View>: View {
    @ObservedObject var viewModel: LookupViewModel
    let style: LookupStyle
    var systemEntryID: String? = nil
    @ViewBuilder var idle: Idle

    var body: some View {
        if let result = viewModel.result {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(LookupSource.allCases) { source in
                    if let message = result.sourceErrors[source] {
                        NoticeBanner(title: "\(source.rawValue)不可用", message: message)
                    }
                }
                if systemEntryID == nil {
                    if let meaning = viewModel.savedMeaning { savedMeaning(meaning) }
                    if let word = result.word {
                        WordEntryView(word: word, style: style, isInVocabulary: viewModel.isInVocabulary,
                                      canToggleVocabulary: viewModel.canToggleVocabulary,
                                      toggleVocabulary: viewModel.toggleVocabulary,
                                      lookUp: { viewModel.lookUp($0) })
                    }
                    if let translation = result.translation {
                        TranslationSection(translation: translation, style: style,
                                           isFallback: result.query.kind == .word)
                        if result.query.kind == .word, result.word == nil {
                            Button(viewModel.isInVocabulary ? "移出生词本" : "加入生词本",
                                   systemImage: viewModel.isInVocabulary ? "bookmark.fill" : "bookmark",
                                   action: viewModel.toggleVocabulary)
                                .buttonStyle(ActionButtonStyle(size: .compact))
                                .disabled(!viewModel.canToggleVocabulary)
                                .keyboardShortcut("d", modifiers: .command)
                        }
                    }
                }
                if systemEntryID == LookupSourceLabel.offlineID, let word = result.offlineWord {
                    WordEntryView(word: word, style: style, isInVocabulary: viewModel.isInVocabulary,
                                  canToggleVocabulary: viewModel.canToggleVocabulary,
                                  toggleVocabulary: viewModel.toggleVocabulary,
                                  lookUp: { viewModel.lookUp($0) })
                }
                ZStack(alignment: .topLeading) {
                    ForEach(result.systemEntries) { entry in
                        SystemDictionaryContent(entry: entry, style: style, isSelected: entry.id == systemEntryID)
                    }
                }
                if result.isEmpty, viewModel.savedMeaning == nil {
                    EmptyState(symbol: "text.magnifyingglass", title: "没有找到“\(result.query.text)”",
                               message: "试试检查拼写，或者改为翻译。")
                }
            }
            .opacity(viewModel.isLoading ? 0.45 : 1)
            .animation(.easeOut(duration: 0.15), value: viewModel.isLoading)
        } else if let meaning = viewModel.savedMeaning {
            savedMeaning(meaning)
        } else if viewModel.isLoading {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 80)
        } else {
            idle
        }
    }

    private func savedMeaning(_ meaning: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("已保存的查询结果").appFont(size: 12).foregroundStyle(GD.Palette.text3)
                if viewModel.isLoading {
                    ProgressView().controlSize(.small).accessibilityLabel("正在查询")
                }
            }
            Text(meaning.cjkSpaced).appFont(size: GD.Reading(style: style).definition)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One entry in the source switcher: 有道 · 英汉, 牛津 · 英英 …
struct LookupSourceLabel: Hashable {
    var id: String?
    var name: String
    var kind: String
    var fullName: String

    static let offlineID = "offline"

    static func all(for result: LookupResult) -> [LookupSourceLabel] {
        let primary: LookupSourceLabel
        if result.translation != nil, result.word == nil {
            primary = .init(id: nil, name: "有道", kind: "翻译", fullName: "有道翻译")
        } else if result.isFromYoudao {
            primary = .init(id: nil, name: "有道", kind: result.query.language == .chinese ? "汉英" : "英汉",
                            fullName: "有道 · 离线补充")
        } else {
            primary = .init(id: nil, name: "离线", kind: "ECDICT", fullName: "ECDICT 离线词典")
        }
        let system: [LookupSourceLabel] = result.systemEntries.map { entry in
            let name = entry.dictionaryName
            if name.contains("Oxford") {
                return .init(id: entry.id, name: "牛津", kind: "英英", fullName: name)
            }
            return .init(id: entry.id, name: String(name.prefix(2)), kind: "词典", fullName: name)
        }
        let offline: [LookupSourceLabel] = result.offlineWord == nil ? []
            : [.init(id: Self.offlineID, name: "离线", kind: "ECDICT", fullName: "ECDICT 离线词典")]
        return [primary] + system + offline
    }
}

/// The panel's footer: how often the word was looked up, and a way into the main window.
struct LookupFooter: View {
    @ObservedObject var viewModel: LookupViewModel
    let result: LookupResult
    let openInMainWindow: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            if result.query.kind == .word, viewModel.lookupCount > 0 {
                Image(systemName: "clock")
                Text("查过 \(viewModel.lookupCount) 次").monospacedDigit()
            }
            Spacer()
            Button(action: openInMainWindow) { Text("在主窗口打开 →") }
                .buttonStyle(.plain)
        }
        .appFont(size: 12)
        .foregroundStyle(GD.Palette.text3)
        .padding(.horizontal, 16)
        .frame(height: 40)
    }
}

enum Pronouncer {
    private static var player: AVPlayer?

    static func play(_ word: String, american: Bool) {
        guard let url = YoudaoClient.pronunciationURL(for: word, american: american) else { return }
        // AVPlayer reads the system cookie store on its own; the audio request must carry no cookie.
        let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPCookiesKey: [HTTPCookie]()])
        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player?.play()
    }
}

// MARK: - Translation

private struct TranslationSection: View {
    let translation: SentenceTranslation
    let style: LookupStyle
    let isFallback: Bool
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if isFallback {
                Text("词典里没有收录，以下是翻译结果").appFont(size: 12).foregroundStyle(GD.Palette.text3)
            }
            Text(translation.source)
                .appFont(size: style == .page ? 19 : 16, serif: true)
                .foregroundStyle(GD.Palette.text2)
                .textSelection(.enabled)
            Text(translation.translated)
                .appFont(size: style == .page ? 22 : 17)
                .foregroundStyle(GD.Palette.text)
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(translation.translated, forType: .string)
                copied = true
            } label: {
                Label(copied ? "已复制" : "复制译文", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact, foreground: GD.Palette.text2))
        }
    }
}

// MARK: - System dictionaries

/// Keep each dictionary loaded while the source switcher changes the visible content.
private struct SystemDictionaryContent: View {
    let entry: SystemDictionaryEntry
    let style: LookupStyle
    let isSelected: Bool
    @State private var height: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let html = entry.html {
                DictionaryHTMLView(html: html, styleSheetURL: entry.styleSheetURL, style: style, contentHeight: $height)
                    .frame(height: max(height, 40))
            } else if let text = entry.plainText {
                Text(text.cjkSpaced).appFont(size: GD.Reading(style: style).definition).foregroundStyle(GD.Palette.text).textSelection(.enabled)
            }
        }
        .frame(height: isSelected ? nil : 0, alignment: .top)
        .clipped()
        .opacity(isSelected ? 1 : 0)
        .allowsHitTesting(isSelected)
        .accessibilityHidden(!isSelected)
    }
}
