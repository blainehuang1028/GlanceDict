import SwiftUI

/// Where a result is drawn: the main window's wide page or the 380 pt floating panel.
enum LookupStyle {
    case page, panel
}

/// A dictionary entry. The page lays sections out in a labelled grid; the panel stacks them.
struct WordEntryView: View {
    let word: WordEntry
    let style: LookupStyle
    let isInVocabulary: Bool
    let canToggleVocabulary: Bool
    let toggleVocabulary: () -> Void
    let lookUp: (String) -> Void

    private var reading: GD.Reading { .init(style: style) }

    var body: some View {
        switch style {
        case .page: page
        case .panel: panel
        }
    }

    // MARK: Page

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(word.headword)
                        .appFont(size: reading.headword, serif: true)
                        .tracking(-1.2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .textSelection(.enabled)
                    phonetics(textSize: reading.phonetic, speakerSize: 26)
                    prototypeLink
                }
                Spacer(minLength: 16)
                if !word.senses.isEmpty || isInVocabulary {
                    vocabularyButton
                }
            }
            .padding(.bottom, 24)
            if !word.senses.isEmpty {
                PageSection(title: "释义") {
                    VStack(alignment: .leading, spacing: 10) {
                        senses(posSize: reading.definition, meaningSize: reading.definition)
                        if let definition = word.englishDefinition, !definition.isEmpty {
                            Text(definition.cjkSpaced).appFont(size: 14).foregroundStyle(GD.Palette.text2)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if !word.examples.isEmpty {
                PageSection(title: "例句") { examples(sourceSize: reading.example, translationSize: reading.translation, spacing: 18) }
            }
            if !word.forms.isEmpty {
                PageSection(title: "词形") { forms }
            }
            if !word.relatedGroups.isEmpty {
                PageSection(title: "同根") { relatedWords(wordWidth: 150) }
            }
            if !word.phrases.isEmpty {
                PageSection(title: "短语") { phrases }
            }
        }
    }

    private var vocabularyButton: some View {
        Button(action: toggleVocabulary) {
            Label(isInVocabulary ? "已加入生词本" : "加入生词本",
                  systemImage: isInVocabulary ? "bookmark.fill" : "bookmark")
        }
        .buttonStyle(ActionButtonStyle(size: .large))
        .disabled(!canToggleVocabulary)
        .keyboardShortcut("d", modifiers: .command)
        .help(isInVocabulary ? "移出生词本（⌘D）" : "加入生词本（⌘D）")
    }

    // MARK: Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(word.headword)
                    .appFont(size: reading.headword, serif: true)
                    .tracking(-0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                if !word.senses.isEmpty || isInVocabulary {
                    Button(action: toggleVocabulary) {
                        Label(isInVocabulary ? "已加入" : "生词本",
                              systemImage: isInVocabulary ? "bookmark.fill" : "bookmark")
                            .appFont(size: 12, weight: .medium)
                    }
                    .buttonStyle(ActionButtonStyle(variant: isInVocabulary ? .primary : .outline, size: .compact))
                    .disabled(!canToggleVocabulary)
                    .keyboardShortcut("d", modifiers: .command)
                    .help(isInVocabulary ? "移出生词本（⌘D）" : "加入生词本（⌘D）")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                phonetics(textSize: reading.phonetic, speakerSize: 22)
                prototypeLink
            }
            .padding(.top, 6)
            if !word.senses.isEmpty {
                senses(posSize: reading.definition, meaningSize: reading.definition).padding(.top, 18)
            }
            if !word.relatedGroups.isEmpty || !word.forms.isEmpty {
                PanelSection(title: "同根词") {
                    VStack(alignment: .leading, spacing: 10) {
                        if !word.relatedGroups.isEmpty { relatedWords(wordWidth: 72) }
                        if !word.forms.isEmpty {
                            Text(word.forms.map { "\($0.name) \($0.value)" }.joined(separator: "  "))
                                .appFont(size: 13).foregroundStyle(GD.Palette.text3)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            if !word.phrases.isEmpty {
                PanelSection(title: "短语") { phrases }
            }
            if !word.examples.isEmpty {
                PanelSection(title: "例句") { examples(sourceSize: reading.example, translationSize: reading.translation, spacing: 14) }
            }
        }
    }

    // MARK: Pieces

    private func phonetics(textSize: CGFloat, speakerSize: CGFloat) -> some View {
        FlowLayout(spacing: 18) {
            if let uk = word.ukPhonetic {
                phonetic(label: "英", value: uk, american: false, textSize: textSize, speakerSize: speakerSize)
            }
            if let us = word.usPhonetic {
                phonetic(label: "美", value: us, american: true, textSize: textSize, speakerSize: speakerSize)
            }
            if let pinyin = word.pinyin {
                Text(pinyin).appFont(size: textSize).foregroundStyle(GD.Palette.text2)
            }
        }
    }

    private func phonetic(label: String, value: String, american: Bool, textSize: CGFloat,
                          speakerSize: CGFloat) -> some View {
        HStack(spacing: 8) {
            Text("\(label) /\(value)/").appFont(size: textSize).foregroundStyle(GD.Palette.text2)
                .fixedSize()
                .textSelection(.enabled)
            SpeakerButton(word: word.headword, american: american, size: speakerSize)
        }
    }

    @ViewBuilder
    private var prototypeLink: some View {
        if let prototype = word.prototype, prototype.caseInsensitiveCompare(word.headword) != .orderedSame {
            Button { lookUp(prototype) } label: {
                Text("原形 ").foregroundStyle(GD.Palette.text3) + Text(prototype).foregroundStyle(GD.Palette.text)
            }
            .buttonStyle(.plain)
            .appFont(size: 12)
        }
    }

    /// Part of speech (or, for Chinese → English, the English word) in its own column, so every
    /// meaning starts at the same x.
    private func senses(posSize: CGFloat, meaningSize: CGFloat) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 10) {
            ForEach(word.senses, id: \.self) { sense in
                GridRow {
                    HStack(spacing: 6) {
                        if let english = sense.englishWord {
                            LinkWord(text: english, size: meaningSize) { lookUp(english) }
                        }
                        if let pos = sense.partOfSpeech { PartOfSpeech(text: pos, size: posSize) }
                    }
                    .fixedSize()
                    Text(sense.meaning.cjkSpaced)
                        .appFont(size: meaningSize)
                        .foregroundStyle(GD.Palette.text)
                        .lineSpacing(reading.lineSpacing)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func examples(sourceSize: CGFloat, translationSize: CGFloat, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(word.examples, id: \.self) { example in
                VStack(alignment: .leading, spacing: 6) {
                    Text(Self.emphasizing(word.headword, in: example.source))
                        .appFont(size: sourceSize, serif: true)
                        .lineSpacing(reading.lineSpacing)
                        .foregroundStyle(GD.Palette.text)
                    Text(example.translation.cjkSpaced).appFont(size: translationSize).foregroundStyle(GD.Palette.text2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            }
        }
    }

    private var forms: some View {
        FlowLayout(spacing: 22) {
            ForEach(word.forms, id: \.self) { form in
                Button { lookUp(form.value) } label: {
                    HStack(spacing: 6) {
                        Text(form.value).foregroundStyle(GD.Palette.text)
                        Text(form.name).foregroundStyle(GD.Palette.text2)
                    }
                    .appFont(size: 15)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func relatedWords(wordWidth: CGFloat) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 10) {
            ForEach(word.relatedGroups, id: \.self) { group in
                ForEach(group.words, id: \.self) { related in
                    GridRow {
                        PartOfSpeech(text: group.partOfSpeech, size: 15)
                        LinkWord(text: related.text, size: 15) { lookUp(related.text) }
                            .fixedSize()
                            .frame(minWidth: wordWidth, alignment: .leading)
                        Text(related.meaning.cjkSpaced).appFont(size: 15).foregroundStyle(GD.Palette.text2).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private var phrases: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(word.phrases, id: \.self) { phrase in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    LinkWord(text: phrase.text, size: 14) { lookUp(phrase.text) }
                    Text(phrase.meaning.cjkSpaced).appFont(size: 14).foregroundStyle(GD.Palette.text2).lineLimit(2)
                }
            }
        }
    }

    /// Colors each occurrence of the looked-up word with the mark color.
    static func emphasizing(_ word: String, in sentence: String) -> AttributedString {
        var text = AttributedString(sentence)
        var searchStart = text.startIndex
        while let range = text[searchStart...].range(of: word, options: .caseInsensitive) {
            text[range].foregroundColor = GD.Palette.mark
            searchStart = range.upperBound
        }
        return text
    }
}

/// Italic serif part of speech in its word-class color, no background.
struct PartOfSpeech: View {
    let text: String
    var size: CGFloat = 16

    var body: some View {
        Text(text).appFont(size: size, serif: true, italic: true).foregroundStyle(GD.POS.color(for: text))
    }
}

/// A word that looks itself up, underlined like the design's links.
private struct LinkWord: View {
    let text: String
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .appFont(size: size)
                .foregroundStyle(GD.Palette.text)
                .padding(.bottom, 2)
                .overlay(alignment: .bottom) { Rectangle().fill(GD.Palette.lineStrong).frame(height: 1) }
        }
        .buttonStyle(.plain)
    }
}

/// The page's grid row: a label column, then the content, with a separator above.
private struct PageSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(title).appFont(size: 12).foregroundStyle(GD.Palette.text3)
                .frame(width: GD.Reading(style: .page).labelColumn, alignment: .leading)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, GD.Reading(style: .page).sectionGap)
        .overlay(alignment: .top) { Rectangle().fill(GD.Palette.separator).frame(height: 1) }
    }
}

/// The panel's stacked section: separator, small label, content.
private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Rectangle().fill(GD.Palette.separator).frame(height: 1).padding(.bottom, 8)
            Text(title).appFont(size: 12).foregroundStyle(GD.Palette.text3)
            content
        }
        .padding(.top, GD.Reading(style: .panel).sectionGap)
    }
}
