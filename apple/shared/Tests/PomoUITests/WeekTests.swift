import Foundation
import Testing
@testable import PomoUI

private let minute: Int64 = 60_000
private let hour: Int64 = 3_600_000
private let day = StatsRange.dayMs

private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A random history as the Daemon holds it: blocks one after another, with pauses, any outcome, the last one
/// perhaps running or paused. `stored` is the elapsed time its statistics add up (spec/events.md, Clarification 2);
/// the blocks list gives a running block's elapsed time up to now instead.
private struct RandomWeek {
    var nowMs: Int64
    var tz: Int
    var blocks: [Block] = []
    var stored: [String: Int64] = [:]

    init(seed: UInt64) {
        var g = Seeded(state: seed)
        tz = [-600, -300, 0, 120, 345, 420, 840].randomElement(using: &g)!
        nowMs = 20_000 * day + Int64.random(in: 0..<day, using: &g)
        var t = nowMs - Int64.random(in: 0...(9 * day), using: &g)
        let longest = [2 * hour, 30 * hour].randomElement(using: &g)!
        while t < nowMs, blocks.count < 400 {
            let id = "b\(blocks.count)"
            let planned = Int64.random(in: 1...120, using: &g) * minute
            var elapsed: Int64 = 0, clock = t, phase = "running", outcome: String?, sinceMs = t
            while true {
                let left = planned - elapsed
                let run = Bool.random(using: &g) ? left : Int64.random(in: 0...left, using: &g)
                if clock + run > nowMs { break }  // still running now
                clock += run; elapsed += run
                if run == left { outcome = "completed"; break }
                if Bool.random(using: &g) { outcome = ["skipped", "abandoned"].randomElement(using: &g)!; break }
                phase = "paused"
                let pause = Int64.random(in: 0...hour, using: &g)
                if clock + pause > nowMs { break }
                clock += pause; phase = "running"; sinceMs = clock
            }
            if outcome != nil { phase = "ended" }
            stored[id] = elapsed
            blocks.append(Block(
                id: id, kind: [.focus, .focus, .shortBreak].randomElement(using: &g)!,
                source: ["user", "agent:claude", "agent:pi"].randomElement(using: &g)!, startedMs: t, plannedMs: planned,
                elapsedMs: phase == "running" ? elapsed + nowMs - sinceMs : elapsed, phase: phase, outcome: outcome,
                endedMs: outcome == nil ? nil : clock))
            if outcome == nil { break }
            t = clock + Int64.random(in: 0...longest, using: &g)
        }
    }

    func inRange(_ from: Int64, _ to: Int64) -> [Block] { blocks.filter { $0.startedMs >= from && $0.startedMs < to } }

    func stats(_ from: Int64, _ to: Int64) -> Stats {
        let focus = inRange(from, to).filter { $0.kind == .focus }
        let byDay = Dictionary(grouping: focus) {
            StatsRange.dayKey(dayStartMs: StatsRange.dayStart(nowMs: $0.startedMs, tzOffsetMin: tz), tzOffsetMin: tz)
        }
        return Stats(
            focusMs: focus.reduce(0) { $0 + stored[$1.id]! }, completedFocus: focus.count { $0.outcome == "completed" },
            groups: byDay.map { key, blocks in StatGroup(key: key, focusMs: blocks.reduce(0) { $0 + stored[$1.id]! }, completedFocus: 0) })
    }
}

/// Answers like the Daemon: newest first, at most `limit`.
private final class WeekAPI: PomoAPI, @unchecked Sendable {
    let weeks: Box<[RandomWeek]>
    let reads = Box(0)
    init(_ weeks: RandomWeek...) { self.weeks = Box(weeks) }

    func status() async throws -> Status { fatalError() }
    func send(_ command: Command, source: String?) async throws -> CommandResult { fatalError() }
    func stats(fromMs: Int64?, toMs: Int64?, tzOffsetMin: Int, groupBy: StatsGroupBy) async throws -> Stats {
        weeks.value[0].stats(fromMs!, toMs!)
    }
    func blocks(fromMs: Int64?, toMs: Int64?, limit: Int?) async throws -> [Block] {
        reads.value += 1
        // With two weeks given, the first list of blocks is newer than the totals read beside it.
        let week = weeks.value.last!
        let all = week.inRange(fromMs!, toMs!).sorted { ($0.startedMs, $0.id) > ($1.startedMs, $1.id) }
        return Array(all.prefix(limit ?? 100))
    }
    func stream() -> AsyncThrowingStream<StreamEvent, Error> { fatalError() }
}

@MainActor @Suite struct WeekStartersTests {
    @Test func totalsByStarterEqualTheDaemonsForAnyWeek() async {
        var live = 0
        for seed in 0..<500 as Range<UInt64> {
            let week = RandomWeek(seed: seed)
            let vm = StatsViewModel(connector: { WeekAPI(week) }, clock: { week.nowMs }, tzOffsetMin: { week.tz })
            await vm.load()
            let (from, to) = StatsRange.lastDays(7, nowMs: week.nowMs, tzOffsetMin: week.tz)
            let daemon = week.stats(from, to)
            #expect(vm.weekStarters.reduce(0) { $0 + $1.focusMs } == daemon.focusMs, "seed \(seed)")
            #expect(vm.weekStarters.reduce(0) { $0 + $1.completedFocus } == daemon.completedFocus, "seed \(seed)")
            for total in vm.weekStarters {
                let own = week.inRange(from, to).filter { $0.kind == .focus && $0.starter == total.starter }
                #expect(total.focusMs == own.reduce(0) { $0 + week.stored[$1.id]! }, "seed \(seed) \(total.starter)")
            }
            // The picture's days add up to the same days as the Daemon's.
            let layout = WeekLayout(blocks: vm.weekBlocks, nowMs: week.nowMs, tzOffsetMin: week.tz)
            #expect(layout.days.map(\.focusMs) == vm.days.map(\.focusMs), "seed \(seed)")
            if week.blocks.last?.outcome == nil, week.blocks.last?.kind == .focus { live += 1 }
        }
        #expect(live > 50)  // the rule was tried with live blocks
    }

    @Test func readsAgainWhenTotalsAndBlocksDisagree() async {
        // A 25-minute block ended between the two reads: only the blocks list has it.
        var before = RandomWeek(seed: 1)
        before.blocks = []
        var after = before
        after.blocks = [Block(id: "x", kind: .focus, startedMs: before.nowMs - 25 * minute, plannedMs: 25 * minute,
                              elapsedMs: 25 * minute, phase: "ended", outcome: "completed", endedMs: before.nowMs)]
        after.stored = ["x": 25 * minute]
        let api = WeekAPI(before, after), week = before
        let vm = StatsViewModel(
            connector: { api },
            clock: { if api.reads.value == 1 { api.weeks.value = [api.weeks.value.last!] }; return week.nowMs },
            tzOffsetMin: { week.tz })
        await vm.load()
        #expect(vm.weekFocusMs == 25 * minute)
        #expect(vm.weekStarters == [StarterTotal(starter: .you, focusMs: 25 * minute, completedFocus: 1)])
    }

    @Test func readsMoreBlocksThanOnePageHolds() async throws {
        var week = RandomWeek(seed: 1)
        // 25 blocks, four at a time in the same millisecond, so a page can end inside such a group.
        week.blocks = (0..<25).map { Block(id: "b\($0)", kind: .focus, startedMs: Int64($0 / 4), plannedMs: 1) }
        let all = try await StatsViewModel.allBlocks(WeekAPI(week), from: 0, to: 100, page: 10)
        #expect(Set(all.map(\.id)).count == 25 && all.count == 25)
    }
}

@Suite struct WeekLayoutTests {
    private static let now = 20_000 * day + 10 * hour + 7 * minute

    private func block(
        _ id: String, _ start: Int64, _ end: Int64?, focused: Int64? = nil, phase: String = "ended",
        source: String = "user", label: String? = "Email", outcome: String? = "completed"
    ) -> WeekBlock {
        let length = focused ?? ((end ?? start) - start)
        return WeekBlock(
            Block(id: id, kind: .focus, label: label, source: source, startedMs: start, plannedMs: 25 * minute,
                  elapsedMs: length, phase: phase, outcome: phase == "ended" ? outcome : nil, endedMs: phase == "ended" ? end : nil),
            countedMs: length, readAtMs: Self.now)
    }

    @Test func placeAndHeightFollowTheClockForAnyWeek() {
        for seed in 0..<500 as Range<UInt64> {
            let week = RandomWeek(seed: seed)
            let (from, to) = StatsRange.lastDays(7, nowMs: week.nowMs, tzOffsetMin: week.tz)
            let blocks = WeekBlock.counted(week.inRange(from, to), totalMs: week.stats(from, to).focusMs, readAtMs: week.nowMs).blocks
            let l = WeekLayout(blocks: blocks, nowMs: week.nowMs, tzOffsetMin: week.tz)
            #expect(l.days.count == 7 && l.days[6].startMs + day == to, "seed \(seed)")
            #expect(l.hours.lowerBound >= 0 && l.hours.upperBound <= 24 && l.hours.count - 1 >= 5, "seed \(seed)")
            for s in l.segments {
                // Inside its own day and inside the axis.
                #expect(s.startMs >= 0 && s.startMs <= s.endMs && s.endMs <= day, "seed \(seed) \(s.id)")
                #expect(l.fraction(s.startMs) >= 0 && l.fraction(s.endMs) <= 1, "seed \(seed) \(s.id)")
                // The height is the length on the clock, on the scale every day shares.
                let height = l.fraction(s.endMs) - l.fraction(s.startMs)
                #expect(abs(height * Double(l.hours.count - 1) * Double(hour) - Double(s.endMs - s.startMs)) < 1, "seed \(seed) \(s.id)")
            }
            for b in blocks {
                // Put together again, the parts are the block from its start to its end.
                let parts = l.segments.filter { $0.block.id == b.id }
                let end = min(b.endMs ?? week.nowMs, to)
                #expect(parts.first.map { l.days[$0.day].startMs + $0.startMs } == b.block.startedMs, "seed \(seed) \(b.id)")
                #expect(parts.last.map { l.days[$0.day].startMs + $0.endMs } == end, "seed \(seed) \(b.id)")
                #expect(parts.reduce(0) { $0 + $1.endMs - $1.startMs } == end - b.block.startedMs, "seed \(seed) \(b.id)")
            }
            // One Timer: no two blocks share a moment of a day.
            for (a, b) in zip(l.segments, l.segments.dropFirst()) where a.day == b.day {
                #expect(a.endMs <= b.startMs, "seed \(seed) \(a.id) \(b.id)")
            }
        }
    }

    @Test func aBlockOverMidnightIsSplit() throws {
        let midnight = 19_999 * day
        let l = WeekLayout(blocks: [block("n", midnight - 20 * minute, midnight + 5 * minute)], nowMs: Self.now, tzOffsetMin: 0)
        #expect(l.segments.map(\.day) == [4, 5])
        let evening = try #require(l.segments.first), morning = try #require(l.segments.last)
        #expect(evening.endMs == day && evening.continuesIntoNextDay && !evening.continuesFromDayBefore)
        #expect(morning.startMs == 0 && morning.endMs == 5 * minute && morning.continuesFromDayBefore)
        #expect(l.hours == 0...24)
        // Ending exactly at midnight leaves nothing on the next day.
        let whole = WeekLayout(blocks: [block("m", midnight - 20 * minute, midnight)], nowMs: Self.now, tzOffsetMin: 0)
        #expect(whole.segments.map(\.day) == [4] && !whole.segments[0].continuesIntoNextDay)
    }

    /// Start and end in minutes after midnight.
    @Test(arguments: [
        (510, 775, 8...13), (360, 1380, 6...23), (600, 625, 8...13), (0, 25, 0...5), (1410, 1435, 19...24),
    ] as [(Int64, Int64, ClosedRange<Int>)])
    func theAxisIsWholeHoursAndAtLeastFive(start: Int64, end: Int64, hours: ClosedRange<Int>) {
        let yesterday = 19_999 * day
        let l = WeekLayout(
            blocks: [block("a", yesterday + start * minute, yesterday + end * minute)], nowMs: Self.now, tzOffsetMin: 0)
        #expect(l.hours == hours)
        // It is 10:07: the line for now is there only when the axis reaches it.
        let now = 10 * hour + 7 * minute
        #expect(l.nowMs == (hours.contains(10) ? now : nil))
    }

    @Test func timesFollowTheReadersClock() {
        let l = WeekLayout(blocks: [], nowMs: Self.now, tzOffsetMin: 0)
        let british = WeekWords(layout: l, locale: Locale(identifier: "en_GB"))
        #expect([british.time(Self.now - hour), british.hour(9, short: false), british.hour(9, short: true)] == ["09:07", "09:00", "09"])
        let american = WeekWords(layout: l, locale: Locale(identifier: "en_US"))
        let words = [american.time(Self.now - hour), american.hour(9, short: false)]
        #expect(words.map { $0.replacingOccurrences(of: "\u{202F}", with: " ") } == ["9:07 AM", "9 AM"])
        // Without AM the system writes "9" or, before macOS 27, "09".
        #expect(["9", "09"].contains(american.hour(9, short: true)))
    }

    @Test func liveBlocksReachTheirEndOrNow() {
        let start = 20_000 * day + 10 * hour
        let running = block("r", start, nil, focused: 7 * minute, phase: "running")
        #expect(running.endMs == start + 25 * minute)
        #expect(running.focusedMs(at: Self.now + 3 * minute) == 10 * minute)
        let paused = block("p", start - 30 * minute, nil, focused: 7 * minute, phase: "paused")
        let l = WeekLayout(blocks: [paused], nowMs: Self.now, tzOffsetMin: 0)
        #expect(l.segments.first?.endMs == 10 * hour + 7 * minute)
        #expect(paused.focusedMs(at: Self.now + 3 * minute) == 7 * minute)
    }

    @Test func factsSayEverythingAboutABlock() {
        let start = 20_000 * day + 9 * hour
        let blocks = [
            block("a", start, start + 40 * minute, focused: 25 * minute, source: "agent:claude", label: "Refactor sync"),
            block("b", start, start + 7 * minute, label: nil, outcome: "abandoned"),
            block("c", 20_000 * day - 10 * minute, 20_000 * day + 15 * minute),
            block("d", start + hour, nil, focused: 7 * minute, phase: "running", source: "agent:claude", label: "Review"),
        ]
        let words = WeekWords(layout: WeekLayout(blocks: blocks, nowMs: Self.now, tzOffsetMin: 0), locale: Locale(identifier: "en_GB"))
        #expect(blocks.map(words.facts) == [
            "Refactor sync, started by claude. Friday 4 October, 09:00 to 09:40, 25 min focused",
            "No label, started by you. Friday 4 October, 09:00 to 09:07, 7 min focused, stopped",
            "Email, started by you. Thursday 3 October, 23:50 to Friday 4 October, 00:15, 25 min focused",
            "Review, started by claude. Friday 4 October, from 10:00, running until 10:25, 7 min focused so far",
        ])
    }

    @Test func wordsAppearOnlyWhereTheyFit() {
        func lines(_ height: CGFloat, _ source: String, clock: Int64 = 25) -> BlockLines {
            let b = block("a", 0, clock * minute, focused: 25 * minute, source: source)
            let s = WeekLayout.Segment(
                block: b, day: 0, startMs: 0, endMs: clock * minute, continuesFromDayBefore: false, continuesIntoNextDay: false)
            return BlockLines(s, height: height, atMs: Self.now)
        }
        #expect(lines(12, "agent:claude") == .none)
        #expect(lines(20, "agent:claude").label == 1 && !lines(20, "agent:claude").name)
        #expect(lines(32, "agent:claude").label == 1 && lines(32, "agent:claude").name)
        #expect(lines(44, "agent:claude").label == 2 && lines(44, "agent:claude").note == nil)
        #expect(lines(44, "user").label == 3 && !lines(44, "user").name)
        // Longer on the clock than the time focused: the block says how much.
        #expect(lines(44, "agent:claude", clock: 40).note == "25 min")
    }
}
