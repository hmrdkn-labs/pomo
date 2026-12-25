import Foundation

/// A focus block placed on the clock, with the time the Daemon's statistics count for it.
public struct WeekBlock: Equatable, Sendable, Identifiable {
    public var block: Block
    /// `Block.elapsedMs` once the block has ended. For a running block only the time before its last pause or
    /// resume, because that is what the Daemon's totals hold (spec/events.md, "Live blocks in statistics").
    public var countedMs: Int64
    /// When the block ended, or will end if it runs on. Nil while paused: it has no end until it is resumed.
    public var endMs: Int64?
    public var id: String { block.id }

    /// `readAtMs` is when `block` was read; a running block's end follows from its elapsed time at that moment.
    public init(_ block: Block, countedMs: Int64, readAtMs: Int64) {
        self.block = block
        self.countedMs = countedMs
        self.endMs = block.isRunning
            ? readAtMs + max(0, block.plannedMs - block.elapsedMs)
            : block.endedMs
    }

    public var isRunning: Bool { block.isRunning }
    public var isPaused: Bool { block.phase == "paused" }

    /// Focused time at `nowMs`, a live block's running time included.
    public func focusedMs(at nowMs: Int64) -> Int64 {
        guard isRunning, let endMs else { return block.elapsedMs }
        return max(0, block.plannedMs - max(0, endMs - nowMs))
    }
}

extension Block {
    var isRunning: Bool { phase == "running" }
}

extension WeekBlock {
    /// The focus blocks among `blocks`, oldest first, each with the time the Daemon counts for it, and whether
    /// `blocks` and `totalMs` describe the same moment.
    ///
    /// The blocks list gives a running block's time up to now, the statistics only what they have stored. At most
    /// one block runs, so its stored part is what is left of the Daemon's total for the same days (`totalMs`).
    static func counted(_ blocks: [Block], totalMs: Int64, readAtMs: Int64) -> (blocks: [WeekBlock], consistent: Bool) {
        let focus = blocks.filter { $0.kind == .focus }.sorted { ($0.startedMs, $0.id) < ($1.startedMs, $1.id) }
        let rest = totalMs - focus.reduce(0) { $0 + ($1.isRunning ? 0 : $1.elapsedMs) }
        let most = focus.first(where: \.isRunning)?.elapsedMs ?? 0
        let running = min(max(rest, 0), most)
        return (
            focus.map { WeekBlock($0, countedMs: $0.isRunning ? running : $0.elapsedMs, readAtMs: readAtMs) },
            running == rest
        )
    }

    /// Totals by who started the block, the largest first. They add up to the total of `blocks`.
    static func totals(_ blocks: [WeekBlock]) -> [StarterTotal] {
        var by: [Starter: StarterTotal] = [:]
        for b in blocks {
            let starter = b.block.starter
            by[starter, default: StarterTotal(starter: starter, focusMs: 0, completedFocus: 0)].focusMs += b.countedMs
            if b.block.outcome == "completed" { by[starter]!.completedFocus += 1 }
        }
        return by.values
            .filter { $0.focusMs > 0 || $0.completedFocus > 0 }
            .sorted { ($1.focusMs, $0.starter.name) < ($0.focusMs, $1.starter.name) }
    }
}

/// Where the week's blocks stand: seven days ending today, one hour axis for all of them. No drawing here.
public struct WeekLayout: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        /// `yyyy-MM-dd`, the same key as `DayBar.key`.
        public var key: String
        /// Midnight at the start of the day (ms since the epoch).
        public var startMs: Int64
        /// Counted focus time of the blocks that started on this day.
        public var focusMs: Int64
        public var id: String { key }
    }

    /// The part of a block that lies on one day. A block over midnight has one per day.
    public struct Segment: Equatable, Sendable, Identifiable {
        public var block: WeekBlock
        /// Index into `days`.
        public var day: Int
        /// Milliseconds after that day's midnight, in `0...24 h`.
        public var startMs: Int64
        public var endMs: Int64
        public var continuesFromDayBefore: Bool
        public var continuesIntoNextDay: Bool
        public var id: String { "\(block.id)/\(day)" }
    }

    public var days: [Day]
    public var segments: [Segment]
    /// The hour axis, whole hours in `0...24`, at least `minimumHours` apart.
    public var hours: ClosedRange<Int>
    /// Now, in milliseconds after today's midnight; nil when that is outside `hours`.
    public var nowMs: Int64?
    /// The moment this layout is for, and the UTC offset its days are cut with.
    public var atMs: Int64
    public var tzOffsetMin: Int

    public static let minimumHours = 5
    private static let hourMs: Int64 = 3_600_000

    public init(blocks: [WeekBlock], nowMs: Int64, tzOffsetMin: Int) {
        let (from, _) = StatsRange.lastDays(7, nowMs: nowMs, tzOffsetMin: tzOffsetMin)
        var days = (0..<7).map { i in
            let start = from + Int64(i) * StatsRange.dayMs
            return Day(key: StatsRange.dayKey(dayStartMs: start, tzOffsetMin: tzOffsetMin), startMs: start, focusMs: 0)
        }
        var segments: [Segment] = []
        for b in blocks {
            let start = b.block.startedMs
            let end = max(start, b.endMs ?? nowMs)
            for i in days.indices {
                let lo = days[i].startMs, hi = lo + StatsRange.dayMs
                if start >= lo, start < hi { days[i].focusMs += b.countedMs }
                guard start < hi, end > lo || start >= lo else { continue }
                segments.append(Segment(
                    block: b, day: i, startMs: max(start, lo) - lo, endMs: min(end, hi) - lo,
                    continuesFromDayBefore: start < lo, continuesIntoNextDay: end > hi))
            }
        }
        self.days = days
        self.segments = segments
        hours = Self.axis(segments)
        let sinceMidnight = nowMs - days[6].startMs
        self.nowMs = (Int64(hours.lowerBound) * Self.hourMs...Int64(hours.upperBound) * Self.hourMs)
            .contains(sinceMidnight) ? sinceMidnight : nil
        atMs = nowMs
        self.tzOffsetMin = tzOffsetMin
    }

    /// From the earliest start to the latest end in whole hours; a short span grows evenly at both ends, inside the day.
    private static func axis(_ segments: [Segment]) -> ClosedRange<Int> {
        guard let first = segments.map(\.startMs).min(), let last = segments.map(\.endMs).max() else {
            return 9...(9 + minimumHours)
        }
        var lower = Int(first / hourMs)
        var upper = Int((last + hourMs - 1) / hourMs)
        let missing = minimumHours - (upper - lower)
        if missing > 0 {
            lower = min(max(0, lower - missing / 2), 24 - minimumHours)
            upper = lower + minimumHours
        }
        return lower...upper
    }

    /// Place on the axis of a time after midnight: 0 at its first hour, 1 at its last.
    public func fraction(_ ms: Int64) -> Double {
        Double(ms - Int64(hours.lowerBound) * Self.hourMs) / Double(Int64(hours.count - 1) * Self.hourMs)
    }
}
