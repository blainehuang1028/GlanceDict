import SwiftData
import SwiftUI

/// Flashcard review of due vocabulary: see the word, reveal the meaning, grade yourself.
struct ReviewView: View {
    @EnvironmentObject private var store: RecordStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Query(sort: \VocabularyItem.dueAt) private var items: [VocabularyItem]
    let lookUp: (String) -> Void
    let onFinish: () -> Void
    enum Page: String, CaseIterable { case cards = "复习卡片", upcoming = "待复习安排", reviewed = "已复习" }
    @State private var page: Page = .cards
    @State private var visibleCount = 30
    @State private var scheduledItem: VocabularyItem?
    @State private var now = Date()
    @State private var isRevealed = false
    @State private var reviewedThisSession = 0
    @AppStorage(AppSettings.reviewReminderEnabledKey) private var isReminderOn = false

    private var dueItems: [VocabularyItem] { items.filter { $0.dueAt <= now } }

    var body: some View {
        PageScaffold(title: "复习") {
            SegmentedPicker(selection: $page, options: Page.allCases.map { .init(value: $0, title: $0.rawValue) })
        } content: {
            if page != .cards {
                scheduleList
            } else {
                // Centered when it fits; scrolls when large type makes it taller than the window.
                GeometryReader { proxy in
                    ScrollView {
                        Group {
                            if let item = dueItems.first {
                                VStack(spacing: 24) { progress; card(for: item) }
                            } else if items.isEmpty {
                                EmptyState(symbol: "bookmark", title: "生词本是空的",
                                           message: "查词时点「加入生词本」，生词会按遗忘曲线回到这里。")
                            } else {
                                done
                            }
                        }
                        .padding(32)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .onChange(of: page) { visibleCount = 30 }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { now = $0 }
        .sheet(item: $scheduledItem) { item in
            ReviewDateSheet(item: item) { scheduledItem = nil }
        }
    }

    private var progress: some View {
        let total = reviewedThisSession + dueItems.count
        return HStack(spacing: 12) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(GD.Palette.track)
                    Capsule().fill(GD.Palette.text2)
                        .frame(width: total == 0 ? 0 : proxy.size.width * CGFloat(reviewedThisSession) / CGFloat(total))
                }
            }
            .frame(width: 160, height: 4)
            Text("\(reviewedThisSession) / \(total)")
                .appFont(size: 12).monospacedDigit().foregroundStyle(GD.Palette.text3)
        }
        .opacity(total == 0 ? 0 : 1)
        .allowsHitTesting(false)
    }

    private func card(for item: VocabularyItem) -> some View {
        VStack(spacing: 14) {
            Text(item.word)
                .appFont(size: 56, serif: true)
                .tracking(-1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .textSelection(.enabled)
            HStack(spacing: 10) {
                if !item.phonetic.isEmpty {
                    Text("/\(item.phonetic)/").appFont(size: 14).foregroundStyle(GD.Palette.text2)
                }
                SpeakerButton(word: item.word)
            }
            if isRevealed {
                VStack(spacing: 14) {
                    Rectangle().fill(GD.Palette.separator).frame(height: 1).padding(.vertical, 8)
                    Text(item.meaning.cjkSpaced)
                        .appFont(size: 18, weight: .medium)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                    dictionaryExample(for: item)
                        .padding(.bottom, 10)
                    gradeButtons(for: item)
                }
                .transition(Motion.reveal(reducesMotion))
            } else {
                VStack(spacing: 14) {
                    Text("先在心里回想它的意思")
                        .appFont(size: 13).foregroundStyle(GD.Palette.text3)
                        .padding(.top, 18)
                    revealButton
                }
                .transition(.opacity)
            }
        }
        .padding(EdgeInsets(top: 48, leading: 40, bottom: 36, trailing: 40))
        .frame(width: 560)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(GD.Palette.card)
            .shadow(color: .black.opacity(0.10), radius: 12, y: 8))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(GD.Palette.line))
    }

    private var revealButton: some View {
        Button { withAnimation(Motion.change(reducesMotion)) { isRevealed = true } } label: {
            HStack(spacing: 8) {
                Text("显示释义").appFont(size: 14, weight: .medium)
                Text("空格").appFont(size: 11).opacity(0.8)
            }
        }
        .buttonStyle(ActionButtonStyle(size: .large))
        .keyboardShortcut(.space, modifiers: [])
    }

    /// The dictionary example from the word's newest lookup, English and translation on separate lines.
    @ViewBuilder
    private func dictionaryExample(for item: VocabularyItem) -> some View {
        if let example = store.dictionaryExample(for: item.word) {
            let parts = ReviewText.splitExample(example)
            sentence(parts.source, translation: parts.translation, word: item.word, label: "词典例句")
        }
    }

    private func sentence(_ text: String, translation: String?, word: String, label: String) -> some View {
        VStack(spacing: 6) {
            Text(WordEntryView.emphasizing(word, in: text))
                .appFont(size: 17, serif: true)
                .lineSpacing(3)
            if let translation {
                Text(translation.cjkSpaced)
                    .appFont(size: GD.Reading(style: .page).translation)
                    .foregroundStyle(GD.Palette.text2)
            }
            Text(label).appFont(size: 11).foregroundStyle(GD.Palette.text3).padding(.top, 2)
        }
        .multilineTextAlignment(.center)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 6)
    }

    private func gradeButtons(for item: VocabularyItem) -> some View {
        let grades = ReviewSchedule.Grade.allCases
        return HStack(spacing: 10) {
            ForEach(Array(grades.enumerated()), id: \.element) { index, grade in
                Button {
                    guard store.grade(item, grade) else { return }
                    now = Date()
                    reviewedThisSession += 1
                    withAnimation(Motion.change(reducesMotion)) { isRevealed = false }
                } label: {
                    VStack(spacing: 4) {
                        Text(ReviewText.title(of: grade))
                            .appFont(size: 14, weight: .semibold)
                            .foregroundStyle(GD.Palette.text)
                        Text("\(ReviewText.nextReview(step: item.step, grade: grade)) · 按 \(index + 1)")
                            .appFont(size: 11).foregroundStyle(GD.Palette.text3)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(RoundedRectangle(cornerRadius: GD.Metric.buttonRadius, style: .continuous).fill(GD.Palette.chip))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [])
            }
        }
    }

    private var done: some View {
        let copy = ReviewText.doneCopy(gradedThisSession: reviewedThisSession, nextDue: items.first { $0.dueAt > now }?.dueAt,
                                 isReminderOn: isReminderOn)
        return VStack(spacing: 14) {
            Image(systemName: "checkmark")
                .appFont(size: 22, weight: .semibold)
                .foregroundStyle(GD.Palette.onInk)
                .frame(width: 56, height: 56)
                .background(Circle().fill(GD.Palette.ink))
            Text(copy.title).appFont(size: 28, serif: true).multilineTextAlignment(.center).padding(.top, 6)
            if let message = copy.message {
                Text(message).appFont(size: 14).foregroundStyle(GD.Palette.text2).multilineTextAlignment(.center)
            }
            Button("返回查词", action: onFinish).buttonStyle(ActionButtonStyle()).padding(.top, 8)
            ReviewHistoryCard(now: now, lookUp: lookUp).padding(.top, 28)
        }
    }

    private var scheduleList: some View {
        let scheduled = page == .reviewed
            ? items.filter { $0.lastReviewedAt != nil }.sorted { $0.lastReviewedAt! > $1.lastReviewedAt! }
            : items
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(page == .reviewed ? "显示最近一次复习及下次安排。" : "按下次复习时间排列，可逐词调整日期。")
                    .appFont(size: 12).foregroundStyle(GD.Palette.text3)
                if scheduled.isEmpty {
                    EmptyState(symbol: "calendar", title: "还没有记录", message: "加入生词本并完成复习后，会显示在这里。")
                }
                CardList(items: Array(scheduled.prefix(visibleCount))) { item in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.word).appFont(size: 20, serif: true)
                            Text(item.meaning.cjkSpaced).appFont(size: 12).foregroundStyle(GD.Palette.text2).lineLimit(1)
                            if page == .reviewed, let last = item.lastReviewedAt {
                                Text("上次 \(last.formatted(date: .abbreviated, time: .shortened)) · 已复习 \(item.reviewCount) 次")
                                    .appFont(size: 11).foregroundStyle(GD.Palette.text3)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(item.dueAt <= now ? "已到期" : "下次复习").appFont(size: 11).foregroundStyle(GD.Palette.text3)
                            Text(item.dueAt.formatted(date: .abbreviated, time: .shortened)).appFont(size: 12)
                        }
                        Button("调整时间") { scheduledItem = item }.buttonStyle(ActionButtonStyle(variant: .secondary, size: .compact))
                    }.padding(18)
                }
                LoadMoreButton(shown: min(visibleCount, scheduled.count), total: scheduled.count) { visibleCount += 30 }
            }.pageColumn().padding(.bottom, 28)
        }
    }
}
