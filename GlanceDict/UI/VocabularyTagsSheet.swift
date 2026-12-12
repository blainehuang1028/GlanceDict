import SwiftUI

/// Every tag with the number of words using it; renames (merging into an existing tag) and deletes apply to all words.
struct VocabularyTagsSheet: View {
    let vocabulary: [VocabularyItem]
    /// The vocabulary page's tag filter, kept on a tag that still exists.
    @Binding var tagFilter: String?
    @EnvironmentObject private var store: RecordStore
    @Environment(\.dismiss) private var dismiss
    @State private var editingTag: String?
    @State private var draftName = ""
    @State private var deletingTag: String?

    private var allTags: [String] { VocabularyItem.allTags(in: vocabulary) }

    private func wordCount(_ tag: String) -> Int {
        vocabulary.filter { $0.hasTag(tag) }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("管理标签").appFont(size: GD.Dialog.titleSize, serif: true)
            if allTags.isEmpty {
                EmptyState(symbol: "tag", title: "还没有标签", message: "在生词卡片上右键，用「标签」给单词加标签。")
            } else {
                Text("改名会改到所有用这个标签的词；改成已有的标签名，两个标签会合并。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(allTags.enumerated()), id: \.element) { index, tag in
                            if index > 0 { Divider().overlay(GD.Palette.line) }
                            row(tag)
                        }
                    }
                }
                .frame(maxHeight: 320)
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(GD.Palette.chip))
            }
            if let error = store.saveError {
                Text(error).appFont(size: 12).foregroundStyle(GD.Palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(ActionButtonStyle(variant: .secondary)).keyboardShortcut(.cancelAction)
            }
        }
        .padding(GD.Dialog.padding)
        .frame(width: GD.Dialog.width)
        .background(GD.Palette.window)
        .alert("删除标签「\(deletingTag ?? "")」？", isPresented: Binding(get: { deletingTag != nil }, set: { if !$0 { deletingTag = nil } })) {
            Button("删除", role: .destructive) { if let deletingTag { delete(deletingTag) } }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会从 \(wordCount(deletingTag ?? "")) 个词上去掉这个标签，单词本身不删。")
        }
    }

    @ViewBuilder
    private func row(_ tag: String) -> some View {
        HStack(spacing: 8) {
            if editingTag == tag {
                TextField("标签名", text: $draftName)
                    .textFieldStyle(.plain).appFont(size: 13)
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(GD.Palette.field))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(GD.Palette.line))
                    .onSubmit { rename(tag) }
                Button("取消") { editingTag = nil }
                    .buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
                Button("保存") { rename(tag) }
                    .buttonStyle(ActionButtonStyle(size: .compact))
                    .disabled(cleanedDraft == nil)
            } else {
                Text(tag).appFont(size: 13).lineLimit(1)
                Text("\(wordCount(tag)) 个词").appFont(size: 12).foregroundStyle(GD.Palette.text2)
                Spacer(minLength: 8)
                Button("改名") { draftName = tag; editingTag = tag }
                    .buttonStyle(ActionButtonStyle(variant: .outline, size: .compact))
                Button("删除") { deletingTag = tag }
                    .buttonStyle(ActionButtonStyle(variant: .outline, size: .compact))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
    }

    private var cleanedDraft: String? { VocabularyItem.normalizedTags([draftName]).first }

    private func rename(_ tag: String) {
        guard let name = store.renameTag(tag, to: draftName) else { return }
        if let filter = tagFilter, VocabularyItem.isSameTag(filter, tag) || VocabularyItem.isSameTag(filter, name) {
            tagFilter = name
        }
        editingTag = nil
    }

    private func delete(_ tag: String) {
        guard store.removeTag(tag) else { return }
        if let filter = tagFilter, VocabularyItem.isSameTag(filter, tag) { tagFilter = nil }
    }
}
