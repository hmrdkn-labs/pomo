import PomoUI
import SwiftUI

/// The figures beside the week. It scrolls alone when it is longer than the window; the week stays whole.
struct StatsColumn: View {
    var stats: StatsViewModel
    var timer: TimerViewModel
    var reload: () -> Void

    /// At the right edge, where the scroll bar appears.
    static let margin = Tokens.space4

    var body: some View {
        let summary = StatsSummary(stats)
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.space5) {
                if case let .week(oldBecause?) = StatsPhase(stats) { old(oldBecause) }
                StatsNowSection(timer: timer)
                if let total = summary.totalMs {
                    section("Last 7 days", spacing: 0) {
                        Text(formatDuration(ms: total)).font(.figure).lineLimit(1).minimumScaleFactor(0.6)
                        if let note = summary.note {
                            Text(note).font(Tokens.bodyFont).foregroundStyle(Tokens.muted)
                        }
                    }
                }
                if !summary.starters.isEmpty {
                    section("Who started it") { ForEach(summary.starters) { starterRow($0) } }
                }
                named("What it was", summary.labels)
                named("Projects", summary.projects)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Tokens.space1)
            .padding(.trailing, Self.margin)
            .padding(.bottom, Tokens.space5)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func old(_ reason: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.space1) {
            Text("These numbers are old").font(Tokens.headingFont).accessibilityAddTraits(.isHeader)
            Text(verbatim: "New ones could not be read. \(reason)")
                .font(Tokens.bodyFont).foregroundStyle(Tokens.muted).lineLimit(5).help(reason)
            Button("Try again", action: reload)
                .controlSize(.large)
                .disabled(stats.isLoading)
                .padding(.top, Tokens.space1)
        }
    }

    @ViewBuilder private func named(_ title: String, _ rows: [StatsSummary.Row]) -> some View {
        if !rows.isEmpty {
            section(title) {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: row.name).font(Tokens.bodyFont).lineLimit(2).help(row.name)
                        StatsBar(share: row.share, focusMs: row.focusMs, isAgent: false)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.name), \(formatDuration(ms: row.focusMs))")
                }
            }
        }
    }

    private func starterRow(_ row: StatsSummary.StarterRow) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
                SignatureLine(source: row.starter.source).help(row.starter.phrase)
                Spacer(minLength: 0)
                if let blocks = row.blocks {
                    Text(blocks).font(Tokens.bodyFont).monospacedDigit().foregroundStyle(Tokens.muted).fixedSize()
                }
            }
            StatsBar(share: row.share, focusMs: row.focusMs, isAgent: row.starter.isAgent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [row.starter.phrase, row.blocks, formatDuration(ms: row.focusMs)].compactMap(\.self).joined(separator: ", "))
    }
}

private extension Starter {
    var source: String {
        switch self {
        case .you: "user"
        case let .agent(name): "agent:\(name)"
        }
    }
}

@MainActor private func section(
    _ title: String, spacing: CGFloat = Tokens.space2, @ViewBuilder _ content: () -> some View
) -> some View {
    VStack(alignment: .leading, spacing: Tokens.space1) {
        Text(title)
            .font(Tokens.smallFont.weight(.semibold))
            .foregroundStyle(Tokens.muted)
            .accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: spacing) { content() }
    }
}

/// The time left and what runs. Its own view, because it alone changes every second.
private struct StatsNowSection: View {
    var timer: TimerViewModel
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        if let now = StatsNow(timer) {
            section("Now", spacing: 0) {
                CountdownNumerals(now.time, style: .activity, spokenLabel: now.spokenTime)
                    .padding(.vertical, -Tokens.space1)  // New York brings more line height than this needs
                Text(verbatim: now.title).font(Tokens.headingFont).lineLimit(3).help(now.title)
                SignatureLine(source: now.source).help(Starter(source: now.source).phrase)
                Text(end(now.end)).font(Tokens.bodyFont).monospacedDigit().foregroundStyle(Tokens.muted)
            }
        }
    }

    private func end(_ end: StatsNow.End) -> String {
        switch end {
        case let .until(ms): "until \(clockTime(ms: ms, timeZone: timeZone, locale: locale))"
        case .paused: "paused"
        }
    }
}

/// A length and its time. The times share one width, so the bars of every section have the same measure.
private struct StatsBar: View {
    var share: Double
    var focusMs: Int64
    var isAgent: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: Tokens.space2) {
            GeometryReader { geo in
                // Never less than what still reads as a bar, or as a stripe.
                let width = max(isAgent ? 8 : 3, geo.size.width * share)
                bar(width).frame(width: width, height: geo.size.height)
            }
            .frame(height: isAgent ? 8 : 6)
            ZStack(alignment: .trailing) {
                Text(verbatim: "00 h 00 min").hidden()
                Text(formatDuration(ms: focusMs))
            }
            .font(.numeral)
            .fixedSize()
        }
    }

    /// The hand of the week picture: solid for you, striped with rounder corners for an agent.
    @ViewBuilder private func bar(_ width: CGFloat) -> some View {
        if isAgent, width < 12 {
            AgentStripes().clipped()  // too short for an outline with something inside it
        } else if isAgent {
            let shape = RoundedRectangle(cornerRadius: 3)
            AgentStripes().clipShape(shape)
                .overlay(shape.strokeBorder(Tokens.ink, lineWidth: contrast == .increased ? 2 : 1.5))
        } else {
            Rectangle().fill(Tokens.ink)
        }
    }
}
