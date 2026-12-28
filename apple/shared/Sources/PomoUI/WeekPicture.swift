import SwiftUI

/// The last seven days as true time: every focus block from its start to its end, on one hour axis.
/// A block of yours is solid ink. A block an agent started has a striped edge, rounder corners and the agent's name.
/// The running block and the line for now are `accent`. It fills the size it is given, on a `ground` ground.
public struct WeekPicture: View {
    public enum Density: Sendable {
        /// The Mac window: words in the blocks and a total for each day.
        case full
        /// iPhone, about 345 points wide: shapes only, and a tap selects a day.
        case small
    }

    /// The narrowest `small` that has the hours beside it and still gives each day its 44 points. Below it the days
    /// take the whole width and one line of words says the hours, so give it at least `7 * 44`.
    public static let smallWidthWithHours: CGFloat = 7 * 44 + 16

    var blocks: [WeekBlock]
    var density: Density
    var selection: Binding<String?>
    var tzOffsetMin: Int?
    var fixedNowMs: Int64?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Fixed, so that only a tick changes the time: a choice of day or new blocks in between show at once.
    @State private var firstTick = Date.now

    /// `selection` is the key of a day (`WeekLayout.Day.key`), used by `small`. `nowMs` stops the clock at a moment.
    public init(
        blocks: [WeekBlock], density: Density, selection: Binding<String?> = .constant(nil),
        tzOffsetMin: Int? = nil, nowMs: Int64? = nil
    ) {
        self.blocks = blocks; self.density = density; self.selection = selection
        self.tzOffsetMin = tzOffsetMin; self.fixedNowMs = nowMs
    }

    public var body: some View {
        if let fixedNowMs {
            canvas(at: fixedNowMs)
        } else {
            TimelineView(.periodic(from: firstTick, by: 10)) { context in
                canvas(at: Int64(context.date.timeIntervalSince1970 * 1000))
            }
        }
    }

    private func canvas(at nowMs: Int64) -> some View {
        let layout = WeekLayout(
            blocks: blocks, nowMs: nowMs, tzOffsetMin: tzOffsetMin ?? TimeZone.current.secondsFromGMT() / 60)
        return WeekCanvas(layout: layout, density: density, selection: selection)
            // Only the running block and the line for now change between two ticks.
            .animation(reduceMotion ? nil : .linear(duration: 1), value: layout.nowMs)
    }
}

private struct WeekCanvas: View {
    var layout: WeekLayout
    var density: WeekPicture.Density
    @Binding var selection: String?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.locale) private var locale

    static let emptyText = "Focus blocks that you or an agent start are drawn here, at the time they happened."

    private var words: WeekWords { WeekWords(layout: layout, locale: locale) }
    private var headerHeight: CGFloat { density == .full ? 40 : 44 }
    /// Room for half an hour label above the first line and below the last one.
    private let edge: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let gutter = Self.gutter(width: geo.size.width, density: density)
            let column = max(0, (geo.size.width - gutter) / 7)
            let daysHeight = geo.size.height - (gutter == 0 ? Self.hoursLineHeight : 0)
            let plot = CGRect(
                x: gutter, y: headerHeight + edge, width: column * 7,
                height: max(0, daysHeight - headerHeight - edge * 2))
            ZStack(alignment: .topLeading) {
                ForEach(Array(layout.days.enumerated()), id: \.element.id) { i, day in
                    dayColumn(i, day)
                        .frame(width: column, height: daysHeight, alignment: .topLeading)
                        .offset(x: gutter + column * CGFloat(i))
                }
                if !layout.segments.isEmpty { hourLines(plot) }  // above the ground of a selected day
                if layout.segments.isEmpty {
                    Text(Self.emptyText)
                        .font(Tokens.bodyFont)
                        .foregroundStyle(Tokens.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                        .frame(width: geo.size.width, height: plot.height)
                        .offset(y: plot.minY)
                } else {
                    ForEach(layout.segments) { segment($0, plot: plot, column: column) }
                    nowLine(plot, column: column)
                    if gutter == 0 {
                        hoursLine(plot).frame(width: geo.size.width, height: Self.hoursLineHeight).offset(y: daysHeight)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        // The picture has the size it is given, so its few words stop growing where they would no longer fit.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// Room for the hours beside the days; none on an iPhone where a day would become narrower than 44 points.
    static func gutter(width: CGFloat, density: WeekPicture.Density) -> CGFloat {
        switch density {
        case .full: 44
        case .small: width < WeekPicture.smallWidthWithHours ? 0 : min(20, width - 7 * 44)
        }
    }

    // MARK: Hours

    private static let hoursLineHeight: CGFloat = 20

    /// Hours from one line to the next.
    private func hourStep(_ plot: CGRect) -> Int {
        let span = layout.hours.count - 1
        return [1, 2, 3, 4, 6, 12].first { plot.height / CGFloat(span) * CGFloat($0) >= 26 } ?? 24
    }

    /// The hours in words, where there is no room for them beside the lines.
    private func hoursLine(_ plot: CGRect) -> some View {
        let step = hourStep(plot)
        let from = words.hour(layout.hours.lowerBound, short: false), to = words.hour(layout.hours.upperBound, short: false)
        return Text("\(from) to \(to), a line every \(step == 1 ? "hour" : "\(step) hours")")
            .font(.caption2).monospacedDigit()
            .foregroundStyle(Tokens.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityHidden(true)
    }

    private func hourLines(_ plot: CGRect) -> some View {
        let step = hourStep(plot)
        let marks = layout.hours.filter { ($0 - layout.hours.lowerBound) % step == 0 }
        return ForEach(marks, id: \.self) { hour in
            let y = plot.minY + plot.height * layout.fraction(Int64(hour) * 3_600_000)
            Rectangle().fill(Tokens.line)
                .frame(width: plot.width, height: 1)
                .offset(x: plot.minX, y: y - 0.5)
            if plot.minX > 0 {
                Text(words.hour(hour, short: density == .small))
                    .font(.caption2).monospacedDigit()
                    .foregroundStyle(Tokens.muted)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: plot.minX - 6, height: 16, alignment: .trailing)
                    .offset(y: y - 8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Days

    @ViewBuilder private func dayColumn(_ i: Int, _ day: WeekLayout.Day) -> some View {
        switch density {
        case .full:
            VStack(alignment: .leading, spacing: 0) {
                Text(words.dayTitle(i)).font(Tokens.bodyFont.weight(.semibold)).foregroundStyle(Tokens.ink)
                Text(formatDuration(ms: day.focusMs)).font(Tokens.smallFont).monospacedDigit().foregroundStyle(Tokens.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.leading, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words.day(i))
            .accessibilityAddTraits(.isHeader)
        case .small:
            let selected = selection == day.key
            Button { selection = day.key } label: {
                VStack(spacing: 0) {
                    Text(words.weekday(i)).font(.caption).fontWeight(selected || i == 6 ? .semibold : .regular)
                    Text(words.dayNumber(i)).font(.caption).monospacedDigit().fontWeight(selected ? .semibold : .regular)
                    Rectangle().fill(selected ? Tokens.ink : .clear).frame(height: 2).padding(.horizontal, 6).padding(.top, 3)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected || i == 6 ? Tokens.ink : Tokens.muted)
                .padding(.top, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(selected ? Tokens.raised : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(words.day(i))
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    // MARK: Blocks

    private func segment(_ s: WeekLayout.Segment, plot: CGRect, column: CGFloat) -> some View {
        let inset: CGFloat = density == .full ? 2 : 4
        let top = plot.height * layout.fraction(s.startMs)
        let bottom = plot.height * layout.fraction(s.endMs)
        // One point of ground between two blocks that touch; a very short block stays visible.
        let height = max(2, bottom - top - 1)
        let x = plot.minX + column * CGFloat(s.day) + inset
        let width = max(0, column - inset * 2)
        let facts = words.facts(s.block)
        return Group {
            BlockDrawing(
                segment: s, atMs: layout.atMs, elapsed: elapsedPart(s), height: height,
                lines: density == .full ? BlockLines(s, height: height, atMs: layout.atMs) : .none)
                .frame(width: width, height: height)
                .contentShape(Rectangle())
                .help(facts)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(facts)
                .offset(x: x, y: plot.minY + top)
            if density == .full, s.block.isRunning, !s.continuesIntoNextDay {
                RunningWords(block: s.block, until: words.time(s.block.endMs ?? layout.atMs), room: plot.height - bottom - 2)
                    .frame(width: width, alignment: .leading)
                    .offset(x: x, y: plot.minY + bottom + 2)
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(density == .full)
    }

    /// How much of a running block's segment lies before now.
    private func elapsedPart(_ s: WeekLayout.Segment) -> Double {
        guard s.block.isRunning, s.endMs > s.startMs else { return 1 }
        let now = layout.atMs - layout.days[s.day].startMs
        return min(1, max(0, Double(now - s.startMs) / Double(s.endMs - s.startMs)))
    }

    @ViewBuilder private func nowLine(_ plot: CGRect, column: CGFloat) -> some View {
        if let now = layout.nowMs {
            let height: CGFloat = contrast == .increased ? 4 : (density == .full ? 3 : 2)
            // Wider than the blocks on both sides, so it is known by its form as well as its colour.
            Rectangle().fill(Tokens.accent)
                .frame(width: column + 2, height: height)
                .offset(x: plot.minX + column * 6 - 2, y: plot.minY + plot.height * layout.fraction(now) - height / 2)
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel("Now, \(words.time(layout.atMs))")
        }
    }
}

/// What fits in a block of a given height, from the label down.
struct BlockLines: Equatable {
    var label = 0
    var name = false
    var note: String?

    static let none = BlockLines()
    static let lineHeight: CGFloat = 12.5
    static let padding: CGFloat = 2

    private init() {}

    /// The note says what the height does not: that the block is paused, or its focused time when pauses made it
    /// longer on the clock.
    init(_ s: WeekLayout.Segment, height: CGFloat, atMs: Int64) {
        guard !s.block.isRunning else { return }  // its words stand under it
        var free = Int((height - Self.padding * 2) / Self.lineHeight)
        guard free > 0 else { return }
        label = 1; free -= 1
        if s.block.block.starter.isAgent, free > 0 { name = true; free -= 1 }
        let focused = s.block.focusedMs(at: atMs)
        let onClock = (s.block.endMs ?? atMs) - s.block.block.startedMs
        if free > 0, s.block.isPaused || onClock - focused >= 60_000 {
            note = s.block.isPaused ? "paused" : formatDuration(ms: focused)
            free -= 1
        }
        label += free
    }
}

private struct BlockDrawing: View {
    var segment: WeekLayout.Segment
    var atMs: Int64
    var elapsed: Double
    var height: CGFloat
    var lines: BlockLines
    @Environment(\.colorSchemeContrast) private var contrast

    private var isAgent: Bool { segment.block.block.starter.isAgent }
    private var line: CGFloat { contrast == .increased ? 2 : 1.5 }
    private static let band: CGFloat = 7

    var body: some View {
        let shape = outline
        if segment.block.isRunning {
            ZStack(alignment: .top) {
                Tokens.raised
                Group {
                    if isAgent { Hatch(line: line).fill(Tokens.accent) } else { Rectangle().fill(Tokens.accent) }
                }
                .frame(height: height * elapsed)
                .clipped()
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Tokens.accent, lineWidth: line))
        } else if !isAgent {
            shape.fill(Tokens.ink)
                .overlay(alignment: .topLeading) { text(Tokens.ground).padding(.horizontal, 5) }
                .clipShape(shape)
        } else if height < 7 {
            // Too low for an outline with something inside it: stripes alone, still not solid.
            Hatch(line: line).fill(Tokens.ink).clipShape(shape)
        } else {
            ZStack(alignment: .topLeading) {
                Tokens.raised
                Hatch(line: line).fill(Tokens.ink).frame(width: Self.band).clipped()
                text(Tokens.ink).padding(.leading, Self.band + 4).padding(.trailing, 3)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Tokens.ink, lineWidth: line))
        }
    }

    /// Square where midnight cuts the block.
    private var outline: UnevenRoundedRectangle {
        let radius = isAgent ? min(8, height / 2) : min(2, height / 2)
        let top = segment.continuesFromDayBefore ? 0 : radius
        let bottom = segment.continuesIntoNextDay ? 0 : radius
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
    }

    @ViewBuilder private func text(_ color: Color) -> some View {
        if lines.label > 0 {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: segment.block.block.displayLabel).lineLimit(lines.label).fontWeight(.medium)
                if lines.name { StarterName(starter: segment.block.block.starter) }
                if let note = lines.note { Text(note).lineLimit(1).monospacedDigit() }
            }
            .font(.caption2)
            .foregroundStyle(color)
            .padding(.top, BlockLines.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// The words of the running block, under it: today has nothing below the block that runs.
private struct RunningWords: View {
    var block: WeekBlock
    var until: String
    var room: CGFloat

    var body: some View {
        let lines = Int(room / BlockLines.lineHeight)
        if lines > 0 {
            VStack(alignment: .leading, spacing: 0) {
                if lines > 2 { Text("until \(until)").fontWeight(.bold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8) }
                Text(verbatim: block.block.displayLabel).fontWeight(.medium).lineLimit(lines > 3 ? 2 : 1)
                if lines > 1 { StarterName(starter: block.block.starter) }
            }
            .font(.caption2)
            .foregroundStyle(Tokens.ink)
            .background(Tokens.ground)
        }
    }
}

/// The name alone, in the form of the signature.
private struct StarterName: View {
    var starter: Starter
    var body: some View {
        Text(verbatim: starter.name)
            .font(.system(.caption2, design: .serif, weight: .semibold).italic())
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

/// Diagonal stripes: the sign of a block an agent started.
public struct Hatch: Shape {
    var line: CGFloat

    public init(line: CGFloat) { self.line = line }

    public func path(in rect: CGRect) -> Path {
        var lines = Path()
        for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 5.5) {
            lines.move(to: CGPoint(x: x, y: rect.maxY))
            lines.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        }
        return lines.strokedPath(StrokeStyle(lineWidth: line))
    }
}

/// The picture's words: day names, hours, and the full facts of a block for the tooltip and VoiceOver.
struct WeekWords {
    var layout: WeekLayout
    var locale: Locale

    private var timeZone: TimeZone { TimeZone(secondsFromGMT: layout.tzOffsetMin * 60) ?? .gmt }

    private func format(_ ms: Int64, _ style: Date.FormatStyle) -> String {
        var style = style.locale(locale)
        style.timeZone = timeZone
        return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(style)
    }

    func time(_ ms: Int64) -> String { clockTime(ms: ms, timeZone: timeZone, locale: locale) }

    /// "09:00" or "9 AM"; short, "09" or "9".
    func hour(_ hour: Int, short: Bool) -> String {
        let ms = layout.days[0].startMs + Int64(hour % 24) * 3_600_000
        if short {
            return format(ms, .dateTime.hour(
                locale.usesTwelveHours ? .defaultDigits(amPM: .omitted) : .twoDigits(amPM: .omitted)))
        }
        return locale.usesTwelveHours ? format(ms, .dateTime.hour()) : time(ms)
    }

    func weekday(_ i: Int) -> String { format(layout.days[i].startMs, .dateTime.weekday(.abbreviated)) }
    func dayNumber(_ i: Int) -> String { format(layout.days[i].startMs, .dateTime.day()) }
    func dayTitle(_ i: Int) -> String { i == 6 ? "Today" : "\(weekday(i)) \(dayNumber(i))" }

    /// "Thursday 17 December, 3 h 20 min".
    func day(_ i: Int) -> String {
        "\(longDay(layout.days[i].startMs)), \(formatDuration(ms: layout.days[i].focusMs))"
    }

    private func longDay(_ ms: Int64) -> String { format(ms, .dateTime.weekday(.wide).day().month(.wide)) }

    /// Everything the picture knows about a block, whatever its height leaves room for.
    func facts(_ b: WeekBlock) -> String {
        let start = b.block.startedMs, end = b.endMs ?? layout.atMs
        let focused = formatDuration(ms: b.focusedMs(at: layout.atMs))
        let nextDay = StatsRange.dayStart(nowMs: start, tzOffsetMin: layout.tzOffsetMin)
            != StatsRange.dayStart(nowMs: end, tzOffsetMin: layout.tzOffsetMin)
        let until = nextDay ? "\(longDay(end)), \(time(end))" : time(end)
        let what = "\(b.block.displayLabel), \(b.block.starter.phrase)"
        let day = longDay(start)
        if b.isRunning { return "\(what). \(day), from \(time(start)), running until \(until), \(focused) focused so far" }
        if b.isPaused { return "\(what). \(day), from \(time(start)), paused, \(focused) focused so far" }
        let ended = b.block.endedEarlyWord.map { ", \($0)" } ?? ""
        return "\(what). \(day), \(time(start)) to \(until), \(focused) focused\(ended)"
    }
}
