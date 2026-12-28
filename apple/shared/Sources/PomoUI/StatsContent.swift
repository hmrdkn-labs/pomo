import SwiftUI

/// Statistics in the paper-and-ink style, shared by the Mac window and the iPhone tab: three figures in a row,
/// bars per day (today in `accent`), and plain ranked lists. No card backgrounds.
public struct StatsContent: View {
    var stats: StatsViewModel

    public init(stats: StatsViewModel) { self.stats = stats }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space5) {
            HStack(alignment: .top, spacing: Tokens.space3) {
                figure("Today", formatDuration(ms: stats.todayFocusMs))
                figure("This week", formatDuration(ms: stats.weekFocusMs))
                figure("Streak", stats.streakDays == 1 ? "1 day" : "\(stats.streakDays) days")
            }
            if let e = stats.error {
                Text(e).font(Tokens.smallFont).foregroundStyle(Tokens.danger)
            }
            VStack(alignment: .leading, spacing: Tokens.space3) {
                heading("Focus by day")
                bars
            }
            ranking("Labels this week", stats.labels, emptyKey: "No label")
            ranking("Projects this week", stats.projects, emptyKey: "No project")
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(Tokens.headingFont).foregroundStyle(Tokens.muted).accessibilityAddTraits(.isHeader)
    }

    private func figure(_ caption: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space1) {
            Text(value)
                .font(.figure)
                .foregroundStyle(Tokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption).font(Tokens.smallFont).foregroundStyle(Tokens.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let barArea: CGFloat = 120

    private var bars: some View {
        let top = max(stats.days.map(\.focusMs).max() ?? 0, 3_600_000)
        return VStack(spacing: Tokens.space1) {
            HStack(alignment: .bottom, spacing: Tokens.space2) {
                ForEach(Array(stats.days.enumerated()), id: \.element.id) { i, d in
                    let isToday = i == stats.days.count - 1
                    Rectangle()
                        .fill(isToday ? Tokens.accent : Tokens.ink)
                        .frame(height: d.focusMs == 0 ? 0 : max(2, Self.barArea * Double(d.focusMs) / Double(top)))
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.barArea, alignment: .bottom)
                        .accessibilityElement()
                        .accessibilityLabel(d.date.formatted(.dateTime.weekday(.wide)))
                        .accessibilityValue(formatDuration(ms: d.focusMs))
                }
            }
            Hairline()
            HStack(spacing: Tokens.space2) {
                ForEach(Array(stats.days.enumerated()), id: \.element.id) { i, d in
                    Text(d.date.formatted(.dateTime.weekday(.narrow)))
                        .font(Tokens.smallFont.weight(i == stats.days.count - 1 ? .semibold : .regular))
                        .foregroundStyle(i == stats.days.count - 1 ? Tokens.ink : Tokens.muted)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    @ViewBuilder private func ranking(_ title: String, _ groups: [StatGroup], emptyKey: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            heading(title)
            if groups.isEmpty {
                Text("Nothing yet").font(Tokens.smallFont).foregroundStyle(Tokens.muted)
            }
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                if i > 0 { Hairline() }
                HStack(alignment: .firstTextBaseline, spacing: Tokens.space3) {
                    Text(g.key.isEmpty ? emptyKey : g.key)
                        .font(Tokens.bodyFont)
                        .foregroundStyle(Tokens.ink)
                        .lineLimit(1)
                    Spacer(minLength: Tokens.space2)
                    Text(formatDuration(ms: g.focusMs))
                        .font(.numeral)
                        .foregroundStyle(Tokens.ink)
                }
                .padding(.vertical, Tokens.space1)
            }
        }
    }
}
