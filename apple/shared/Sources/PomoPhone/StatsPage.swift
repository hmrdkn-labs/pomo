import PomoUI
import SwiftUI

/// Statistics of the last seven days: three figures, the week picture, the blocks of the chosen day, and where the
/// time went. The app puts it in a scroll view on `ground`, under the title "Stats".
public struct StatsPage: View {
    var stats: StatsViewModel
    /// The key of the chosen day; nil is today, also after midnight.
    @State private var picked: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    /// `day` is the key of the day chosen at first (`DayBar.key`).
    public init(stats: StatsViewModel, day: String? = nil) {
        self.stats = stats
        _picked = State(initialValue: day)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space5) {
            if let error = stats.error {
                Text("Statistics could not be updated: \(error)")
                    .font(Tokens.smallFont)
                    .foregroundStyle(Tokens.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: Tokens.space5) {
                figures
                // On the narrowest iPhone the seven days need part of the margins to stay 44 points wide.
                ViewThatFits(in: .horizontal) {
                    week.frame(minWidth: WeekPicture.smallWidthWithHours)
                    week.padding(.horizontal, -(Tokens.space5 - Tokens.space1))
                }
                .frame(height: 300)
            }
            // Until the first read there is nothing true to show, but its room is kept.
            .opacity(stats.days.isEmpty ? 0 : 1)
            if let chosen, !stats.weekBlocks.isEmpty { daySection(chosen) }
            starters
            ranking("Labels", stats.labels, unnamed: "No label")
            if stats.projects.contains(where: { !$0.key.isEmpty }) {
                ranking("Projects", stats.projects, unnamed: "No project")
            }
        }
        .padding(.horizontal, Tokens.space5)
        .padding(.bottom, Tokens.space5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Tokens.ink)
    }

    private var week: some View {
        WeekPicture(blocks: stats.weekBlocks, density: .small, selection: Binding(
            get: { chosen?.key }, set: { picked = $0 == stats.days.last?.key ? nil : $0 }))
    }

    // MARK: Figures

    private struct Figure: Identifiable {
        var value: String
        var span: String
        var count: String?
        var id: String { span }
    }

    private var allFigures: [Figure] {
        let today = stats.days.last.map { finishedBlocks(stats.weekBlocks, on: $0) } ?? []
        return [
            Figure(value: formatDuration(ms: stats.weekFocusMs), span: "Last 7 days", count: blockCount(stats.weekCompletedFocus)),
            Figure(value: formatDuration(ms: stats.todayFocusMs), span: "Today",
                   count: blockCount(today.count { $0.outcome == "completed" })),
            Figure(value: stats.streakDays == 1 ? "1 day" : "\(stats.streakDays) days", span: "Streak"),
        ]
    }

    @ViewBuilder private var figures: some View {
        if typeSize.isAccessibilitySize {
            figureColumn(.system(.title2, design: .serif, weight: .medium))
        } else {
            // One size for all three: the largest that fits.
            ViewThatFits(in: .horizontal) {
                figureRow(.figure)
                figureRow(.system(.title2, design: .serif, weight: .medium))
                figureRow(.system(.title3, design: .serif, weight: .medium))
                figureRow(.system(.body, design: .serif, weight: .medium))
                figureColumn(.figure)
            }
        }
    }

    private func figureRow(_ font: Font) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Array(allFigures.enumerated()), id: \.element.id) { i, f in
                if i > 0 { Spacer(minLength: Tokens.space3) }
                figure(f, font, separator: ",\n").fixedSize()
            }
        }
    }

    private func figureColumn(_ font: Font) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            ForEach(allFigures) { figure($0, font, separator: ", ") }
        }
    }

    private func figure(_ f: Figure, _ font: Font, separator: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(f.value).font(font)
            Text(f.span + (f.count.map { separator + $0 } ?? ""))
                .font(Tokens.smallFont)
                .foregroundStyle(Tokens.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(f.span + (f.count.map { ", " + $0 } ?? ""))
        .accessibilityValue(f.value)
    }

    // MARK: The chosen day

    private var chosen: DayBar? { chosenDay(picked, in: stats.days) }

    private func daySection(_ day: DayBar) -> some View {
        let isToday = day == stats.days.last
        // Noon, because the days are cut with today's UTC offset, which may be an hour off before a clock change.
        var name = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).day().month(.wide)
        name.capitalizationContext = .beginningOfSentence
        return VStack(alignment: .leading, spacing: Tokens.space2) {
            SectionHead(
                title: isToday ? "Today" : day.date.addingTimeInterval(12 * 3600).formatted(name),
                total: formatDuration(ms: day.focusMs))
            let blocks = finishedBlocks(stats.weekBlocks, on: day)
            if isToday {
                SignedBlockList(blocks: blocks)
            } else {
                SignedBlockList(blocks: blocks, emptyText: "No focus blocks on this day.")
            }
        }
    }

    // MARK: Shares of the week

    @ViewBuilder private var starters: some View {
        if !stats.weekStarters.isEmpty {
            section("Who started it") {
                // The number of blocks goes under every signature when it would shorten one of them.
                ViewThatFits(in: .horizontal) {
                    starterRows(countBelow: false)
                    starterRows(countBelow: true)
                }
            }
        }
    }

    private func starterRows(countBelow: Bool) -> some View {
        let most = stats.weekStarters.map(\.focusMs).max() ?? 0
        let layout = countBelow || typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.space2))
        return VStack(alignment: .leading, spacing: Tokens.space4) {
            ForEach(stats.weekStarters) { total in
                row {
                    layout {
                        SignatureLine(starter: total.starter)
                        // Its own size: with an equal share of the room for both, a short name is cut on some widths.
                        Text(blockCount(total.completedFocus)).font(Tokens.smallFont).foregroundStyle(Tokens.muted)
                            .fixedSize()
                    }
                } time: {
                    total.focusMs
                } bar: {
                    ShareBar(fraction: share(total.focusMs, of: most), height: 8, isStriped: total.starter.isAgent)
                }
            }
        }
    }

    @ViewBuilder private func ranking(_ title: String, _ groups: [StatGroup], unnamed: String) -> some View {
        if let most = groups.map(\.focusMs).max() {
            section(title) {
                ForEach(groups) { group in
                    row {
                        Text(verbatim: group.key.isEmpty ? unnamed : group.key)
                            .font(Tokens.bodyFont)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    } time: {
                        group.focusMs
                    } bar: {
                        ShareBar(fraction: share(group.focusMs, of: most), height: 4, isStriped: false)
                    }
                }
            }
        }
    }

    private func share(_ ms: Int64, of most: Int64) -> Double { most > 0 ? Double(ms) / Double(most) : 0 }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space4) {
            SectionHead(title: title)
            rows()
        }
        .padding(.top, Tokens.space4)
    }

    private func row(
        @ViewBuilder name: () -> some View, time: () -> Int64, @ViewBuilder bar: () -> some View
    ) -> some View {
        let length = Text(formatDuration(ms: time())).font(.numeral)
        return VStack(alignment: .leading, spacing: Tokens.space2) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { name(); length }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
                    name()
                    Spacer(minLength: Tokens.space2)
                    length.fixedSize()
                }
            }
            bar()
        }
        .accessibilityElement(children: .combine)
    }
}

/// A share of the longest one: solid ink, or for an agent the stripes of the week picture.
private struct ShareBar: View {
    var fraction: Double
    var height: CGFloat
    var isStriped: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geo in
            Group {
                if isStriped {
                    let shape = RoundedRectangle(cornerRadius: height / 2)
                    let line: CGFloat = contrast == .increased ? 2 : 1.5
                    Hatch(line: line).fill(Tokens.ink)
                        .clipShape(shape)
                        .overlay(shape.strokeBorder(Tokens.ink, lineWidth: line))
                } else {
                    Rectangle().fill(Tokens.ink)
                }
            }
            .frame(width: max(height, geo.size.width * fraction))
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The picked day while the week still has it, else today.
func chosenDay(_ picked: String?, in days: [DayBar]) -> DayBar? {
    days.first { $0.key == picked } ?? days.last
}

/// The blocks that started on `day` and have ended, newest first.
func finishedBlocks(_ blocks: [WeekBlock], on day: DayBar) -> [Block] {
    let start = Int64(day.date.timeIntervalSince1970 * 1000)
    return blocks.reversed().map(\.block).filter {
        $0.outcome != nil && $0.startedMs >= start && $0.startedMs < start + StatsRange.dayMs
    }
}
