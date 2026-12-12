import SwiftData
import SwiftUI

/// 复习记录 under the review page's done state: the last 12 weeks of reviews from SwiftData.
struct ReviewHistoryCard: View {
    @Query private var events: [ReviewEvent]
    private let now: Date
    let lookUp: (String) -> Void
    @State private var selected: Date?

    init(now: Date, lookUp: @escaping (String) -> Void) {
        self.now = now
        self.lookUp = lookUp
        let start = ReviewStats.heatmapStart(now: now)
        _events = Query(filter: #Predicate<ReviewEvent> { $0.date >= start })
    }

    var body: some View {
        let reviews = events.map { ReviewStats.Review(word: $0.word, date: $0.date) }
        ReviewHeatmap(days: ReviewStats.days(reviews, from: ReviewStats.heatmapStart(now: now), now: now),
                      selected: $selected, lookUp: lookUp)
    }
}

/// Weeks as columns, weekdays as rows, ink shaded in four steps. Clicking a day lists its words beside the grid,
/// or under it with large type.
struct ReviewHeatmap: View {
    let days: [ReviewStats.Day]
    @Binding var selected: Date?
    let lookUp: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @AppStorage(AppSettings.fontSizeKey) private var bodySize = AppSettings.defaultFontSize

    private let calendar = Calendar.current
    private static let cell: CGFloat = 14
    private static let gap: CGFloat = 4
    private static var pitch: CGFloat { cell + gap }
    /// Cells keep their size; the month and weekday labels follow the reading size, so their space is measured from it.
    private var labelSize: CGFloat { AppTypography.pointSize(10, bodySize: bodySize) }
    private var labelWidth: CGFloat { (labelSize * 1.6).rounded(.up) }
    private var monthRowHeight: CGFloat { (labelSize * 1.6).rounded(.up) }
    private var listWidth: CGFloat { AppTypography.pointSize(220, bodySize: bodySize) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("最近 \(ReviewStats.heatmapWeeks) 周复习了 \(ReviewStats.wordCount(in: days)) 个词")
                .appFont(size: 13, weight: .medium)
            // Beside the grid at normal sizes; large type puts the day list underneath so the card stays narrow.
            if bodySize < 18 {
                HStack(alignment: .top, spacing: 24) { gridAndLegend; selectedList.frame(width: listWidth, alignment: .topLeading) }
            } else {
                VStack(alignment: .leading, spacing: 16) { gridAndLegend; selectedList.frame(width: listWidth, alignment: .topLeading) }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .fixedSize()
        .foregroundStyle(GD.Palette.text)
        .background(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).fill(GD.Palette.card))
        .overlay(RoundedRectangle(cornerRadius: GD.Metric.cardRadius, style: .continuous).strokeBorder(GD.Palette.line))
    }

    // MARK: Grid

    private var weekCount: Int { (days.count + 6) / 7 }

    private var gridAndLegend: some View {
        VStack(alignment: .leading, spacing: 8) {
            grid.zIndex(1)
            legend
        }
        .fixedSize()
        .zIndex(1)
    }

    private var grid: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                monthLabels
                HStack(alignment: .top, spacing: Self.gap) {
                    weekdayLabels
                    ForEach(0..<weekCount, id: \.self) { week in
                        VStack(spacing: Self.gap) {
                            ForEach(0..<7, id: \.self) { row in
                                let index = week * 7 + row
                                if index < days.count { cell(days[index]) } else { Color.clear.frame(width: Self.cell, height: Self.cell) }
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("最近 12 周的复习记录")
    }

    private func cell(_ day: ReviewStats.Day) -> some View {
        let isSelected = selected == day.start
        return Button {
            withAnimation(Motion.change(reducesMotion)) { selected = isSelected ? nil : day.start }
        } label: {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Self.fill(level: ReviewStats.level(wordCount: day.wordCount)))
                .frame(width: Self.cell, height: Self.cell)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(GD.Palette.text, lineWidth: 1.5)
                            .padding(-2)
                    }
                }
        }
        .buttonStyle(.plain)
        .help("\(dateTitle(day.start)) · \(day.wordCount) 个词")
        .accessibilityLabel("\(dateTitle(day.start))，\(day.wordCount) 个词")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("显示这天复习过的词")
    }

    /// Ink at four strengths; a day without reviews keeps the light track fill.
    static func fill(level: Int) -> Color {
        switch level {
        case 0: return GD.Palette.track
        case 1: return GD.Palette.ink.opacity(0.22)
        case 2: return GD.Palette.ink.opacity(0.45)
        case 3: return GD.Palette.ink.opacity(0.7)
        default: return GD.Palette.ink
        }
    }

    /// A month name above the first week that starts in it.
    private var monthLabels: some View {
        HStack(spacing: Self.gap) {
            Color.clear.frame(width: labelWidth, height: 1)
            ForEach(0..<weekCount, id: \.self) { week in
                let start = days[week * 7].start
                let isNewMonth = week == 0 || !calendar.isDate(start, equalTo: days[(week - 1) * 7].start, toGranularity: .month)
                Text(isNewMonth ? "\(calendar.component(.month, from: start)) 月" : "")
                    .appFont(size: 10).foregroundStyle(GD.Palette.text3)
                    .fixedSize()
                    .frame(width: Self.cell, alignment: .leading)
            }
        }
        .frame(height: monthRowHeight, alignment: .top)
        .accessibilityHidden(true)
    }

    private var weekdayLabels: some View {
        VStack(spacing: Self.gap) {
            ForEach(0..<7, id: \.self) { row in
                let symbols = calendar.veryShortWeekdaySymbols
                Text(row % 2 == 0 ? symbols[(calendar.firstWeekday - 1 + row) % 7] : "")
                    .appFont(size: 10).foregroundStyle(GD.Palette.text3)
                    .fixedSize()
                    .frame(width: labelWidth, height: Self.cell, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("少").appFont(size: 10).foregroundStyle(GD.Palette.text3)
            ForEach(0..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Self.fill(level: level)).frame(width: 10, height: 10)
            }
            Text("多").appFont(size: 10).foregroundStyle(GD.Palette.text3)
        }
        .padding(.leading, labelWidth + Self.gap)
        .accessibilityHidden(true)
    }

    // MARK: Selected day

    @ViewBuilder
    private var selectedList: some View {
        if let selected, let day = days.first(where: { $0.start == selected }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(dateTitle(day.start)) · \(day.wordCount) 个词").appFont(size: 12, weight: .medium)
                    Spacer()
                    Button("收起") { withAnimation(Motion.change(reducesMotion)) { self.selected = nil } }
                        .buttonStyle(.plain).appFont(size: 11).foregroundStyle(GD.Palette.text3)
                }
                if day.words.isEmpty {
                    Text("这天没有复习。").appFont(size: 12).foregroundStyle(GD.Palette.text3)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(day.words, id: \.self) { word in wordRow(word) }
                        }
                    }
                    .frame(maxHeight: 150)
                }
            }
            .id(selected)
            .transition(Motion.reveal(reducesMotion))
        } else {
            Text("点一格，查看那天复习过的词。")
                .appFont(size: 11).foregroundStyle(GD.Palette.text3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, monthRowHeight)
        }
    }

    private func wordRow(_ word: String) -> some View {
        Button { lookUp(word) } label: {
            Text(word).appFont(size: 14, serif: true).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("查看「\(word)」的释义")
    }

    private func dateTitle(_ date: Date) -> String {
        "\(calendar.component(.month, from: date)) 月 \(calendar.component(.day, from: date)) 日"
    }
}
