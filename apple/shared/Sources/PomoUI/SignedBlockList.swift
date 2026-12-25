import SwiftUI

/// Finished blocks as a signed page: start time, label, signature, length, with a thin line above each.
public struct SignedBlockList: View {
    var blocks: [Block]
    var emptyText: String
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `blocks` in the order they are shown, newest first (`TimerViewModel.todayBlocks`); `emptyText` when there are none.
    public init(
        blocks: [Block], emptyText: String = "Focus blocks that you or an agent finish today appear here."
    ) {
        self.blocks = blocks; self.emptyText = emptyText
    }

    public var body: some View {
        if blocks.isEmpty {
            Text(emptyText)
                .font(Tokens.bodyFont)
                .foregroundStyle(Tokens.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Self.rowPadding) {
                ForEach(blocks) { block in
                    Hairline()
                    VStack(alignment: .leading, spacing: Tokens.space1) {
                        time(block)
                        label(block)
                        SignatureLine(source: block.source)
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) { length(block) }
                            VStack(alignment: .leading, spacing: 0) { length(block) }
                        }
                    }
                    .modifier(Spoken(text: spoken(block)))
                }
            }
        } else {
            // A grid, so the times share one width whatever the clock format is.
            Grid(alignment: .topLeading, horizontalSpacing: Tokens.space3, verticalSpacing: Self.rowPadding) {
                ForEach(blocks) { block in
                    Hairline()
                    GridRow(alignment: .firstTextBaseline) {
                        time(block).fixedSize()
                        VStack(alignment: .leading, spacing: 0) {
                            label(block).lineLimit(Self.labelLines).help(block.displayLabel)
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
    private static let rowPadding = Tokens.space2
    private static let labelLines = 1  // the tooltip has the rest
    #else
    private static let rowPadding: CGFloat = 10
    private static let labelLines = 2
    #endif

    private func time(_ block: Block) -> some View {
        Text(clockTime(ms: block.startedMs, timeZone: timeZone, locale: locale))
            .font(Tokens.bodyFont).monospacedDigit().foregroundStyle(Tokens.muted)
    }

    private func label(_ block: Block) -> some View {
        Text(verbatim: block.displayLabel).font(Tokens.bodyFont).foregroundStyle(Tokens.ink)
    }

    @ViewBuilder private func length(_ block: Block) -> some View {
        Text(formatDuration(ms: block.elapsedMs)).font(.numeral).foregroundStyle(Tokens.ink)
        if let word = block.endedEarlyWord {
            Text(word).font(Tokens.smallFont).foregroundStyle(Tokens.muted)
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
public func clockTime(ms: Int64, timeZone: TimeZone, locale: Locale) -> String {
    var style = Date.FormatStyle(locale: locale)
        .hour(locale.usesTwelveHours ? .defaultDigits(amPM: .abbreviated) : .twoDigits(amPM: .omitted))
        .minute(.twoDigits)
    style.timeZone = timeZone
    return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(style)
}

extension Locale {
    var usesTwelveHours: Bool { hourCycle == .oneToTwelve || hourCycle == .zeroToEleven }
}
