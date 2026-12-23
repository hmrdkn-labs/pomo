import SwiftUI

/// Finished blocks as a signed page: start time, label, signature, length, with a thin line above each.
public struct SignedBlockList: View {
    var blocks: [Block]
    @Environment(\.pomoTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var typeSize

    static let emptyText = "Focus blocks that you or an agent finish today appear here."

    /// `blocks` in the order they are shown, newest first (`TimerViewModel.todayBlocks`).
    public init(blocks: [Block]) { self.blocks = blocks }

    public var body: some View {
        if blocks.isEmpty {
            Text(Self.emptyText)
                .pomoFont(.body)
                .foregroundStyle(theme.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Self.rowPadding) {
                ForEach(blocks) { block in
                    Hairline()
                    VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                        time(block)
                        label(block).lineLimit(3)
                        SignatureLine(source: block.source)
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s) { length(block) }
                    }
                    .modifier(Spoken(text: spoken(block)))
                }
            }
        } else {
            // A grid, so the times share one width whatever the clock format is.
            Grid(alignment: .topLeading, horizontalSpacing: Tokens.Spacing.m, verticalSpacing: Self.rowPadding) {
                ForEach(blocks) { block in
                    Hairline()
                    GridRow(alignment: .firstTextBaseline) {
                        time(block).fixedSize()
                        VStack(alignment: .leading, spacing: 0) {
                            label(block).lineLimit(1).help(block.displayLabel)
                            SignatureLine(source: block.source)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 0) { length(block) }
                            .fixedSize()
                            .gridColumnAlignment(.trailing)
                    }
                    .modifier(Spoken(text: spoken(block)))
                }
            }
        }
    }

    #if os(macOS)
    private static let rowPadding = Tokens.Spacing.s
    #else
    private static let rowPadding: CGFloat = 10
    #endif

    private func time(_ block: Block) -> some View {
        Text(clockTime(ms: block.startedMs, timeZone: timeZone, locale: locale))
            .pomoFont(.body).monospacedDigit().foregroundStyle(theme.inkMuted)
    }

    private func label(_ block: Block) -> some View {
        Text(verbatim: block.displayLabel).pomoFont(.body).foregroundStyle(theme.ink)
    }

    @ViewBuilder private func length(_ block: Block) -> some View {
        Text(formatDuration(ms: block.elapsedMs)).pomoFont(.numeral).foregroundStyle(theme.ink)
        if let word = block.endedEarlyWord {
            Text(word).pomoFont(.secondary).foregroundStyle(theme.inkMuted)
        }
    }

    private func spoken(_ block: Block) -> String {
        [
            clockTime(ms: block.startedMs, timeZone: timeZone, locale: locale), block.displayLabel,
            block.starter.phrase, formatDuration(ms: block.elapsedMs), block.endedEarlyWord,
        ].compactMap(\.self).joined(separator: ", ")
    }
}

/// One VoiceOver element for a row.
private struct Spoken: ViewModifier {
    var text: String
    func body(content: Content) -> some View {
        content.accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

/// The time of day in the reader's own format: "9:30 AM", or "09:30" so that times under each other line up.
func clockTime(ms: Int64, timeZone: TimeZone, locale: Locale) -> String {
    var style = Date.FormatStyle(locale: locale)
        .hour(locale.usesTwelveHours ? .defaultDigits(amPM: .abbreviated) : .twoDigits(amPM: .omitted))
        .minute(.twoDigits)
    style.timeZone = timeZone
    return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(style)
}

extension Locale {
    var usesTwelveHours: Bool { hourCycle == .oneToTwelve || hourCycle == .zeroToEleven }
}
