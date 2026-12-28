import Foundation
import PomoUI
import Testing
@testable import PomoMacKit

private let minute: Int64 = 60_000
/// Noon UTC of a day.
private let noon: Int64 = 20_000 * StatsRange.dayMs + 12 * 60 * minute

/// A Daemon in the process: its statistics are counted from its blocks.
@MainActor private final class StatsDaemon: PomoAPI {
    var blocks: [Block] = []
    var streakDays = 0
    var failure: ConnectionError?
    var timer = TimerState(status: .idle)
    var nowMs = noon

    func status() throws -> Status {
        Status(nowMs: nowMs, timer: timer, today: Today(focusMs: 0, completedFocus: 0))
    }

    func send(_ command: Command, source: String?) throws -> CommandResult { CommandResult(timer: timer, replayed: false) }

    func stats(fromMs: Int64?, toMs: Int64?, tzOffsetMin: Int, groupBy: StatsGroupBy) throws -> Stats {
        if let failure { throw failure }
        let groups = Dictionary(grouping: blocks) { block in
            switch groupBy {
            case .day: StatsRange.dayKey(
                dayStartMs: StatsRange.dayStart(nowMs: block.startedMs, tzOffsetMin: tzOffsetMin), tzOffsetMin: tzOffsetMin)
            case .label: block.label ?? ""
            case .project: block.project ?? ""
            }
        }
        let completed = { (blocks: [Block]) in blocks.filter { $0.outcome == "completed" }.count }
        let ms = { (blocks: [Block]) in blocks.reduce(0) { $0 + $1.elapsedMs } }
        return Stats(
            focusMs: ms(blocks), completedFocus: completed(blocks), streakDays: streakDays,
            groups: groups.map { StatGroup(key: $0, focusMs: ms($1), completedFocus: completed($1)) })
    }

    func blocks(fromMs: Int64?, toMs: Int64?, limit: Int?) throws -> [Block] {
        if let failure { throw failure }
        return blocks
    }

    nonisolated func stream() -> AsyncThrowingStream<StreamEvent, Error> { AsyncThrowingStream { _ in } }

    func add(_ label: String?, _ source: String, minutes: Int64, project: String? = nil, outcome: String = "completed") {
        let start = noon - Int64(blocks.count + 1) * 60 * minute
        blocks.append(Block(
            id: "b\(blocks.count)", kind: .focus, label: label, project: project, source: source, startedMs: start,
            plannedMs: 25 * minute, elapsedMs: minutes * minute, phase: "ended", outcome: outcome,
            endedMs: start + minutes * minute))
    }

    func run(_ kind: Kind = .focus, label: String? = nil, paused: Bool = false, plannedMs: Int64 = 25 * minute, leftMs: Int64) {
        let block = Block(
            id: "live", kind: kind, label: label, source: "agent:claude", startedMs: noon, plannedMs: plannedMs,
            phase: paused ? "paused" : "running")
        timer = TimerState(status: paused ? .paused : .running, block: block, remainingMs: leftMs)
    }

    func stats() -> StatsViewModel { StatsViewModel(connector: { self }, clock: { noon }, tzOffsetMin: { 0 }) }

    func timerModel() -> TimerViewModel {
        TimerViewModel(
            settings: PomoSettings(defaults: UserDefaults(suiteName: "pomo-stats-test")!), connector: { self },
            clock: { noon }, runTicker: false, tzOffsetMin: { 0 })
    }
}

@MainActor @Suite struct StatsWindowTests {
    private let daemon = StatsDaemon()

    @Test func theColumnSaysTheWeekInWords() async throws {
        daemon.streakDays = 1
        daemon.add("Write", "user", minutes: 40)
        daemon.add("Write", "agent:claude", minutes: 20)
        daemon.add(nil, "user", minutes: 40, outcome: "skipped")
        let stats = daemon.stats()
        await stats.load()
        var summary = StatsSummary(stats)
        #expect(summary.totalMs == 100 * minute && summary.note == "2 blocks, streak 1 day")
        #expect(summary.starters.map(\.starter) == [.you, .agent("claude")])
        #expect(summary.starters.map(\.blocks) == ["1 block", "1 block"])
        #expect(summary.starters.map(\.share) == [1, 0.25])
        #expect(summary.labels.map(\.name) == ["Write", "No label"])
        #expect(summary.projects.isEmpty, "a week without projects has no such section")

        daemon.add("Email", "user", minutes: 10, project: "Home")
        await stats.load()
        summary = StatsSummary(stats)
        #expect(summary.projects.map(\.name) == ["No project", "Home"])
    }

    @Test func anEmptyWeekIsClaimedOnlyAfterReadingIt() async {
        let stats = daemon.stats()
        #expect(StatsPhase(stats) == .loading)
        await stats.load()
        #expect(StatsPhase(stats) == .week(oldBecause: nil))
        #expect(StatsSummary(stats).isEmpty)
    }

    @Test func oldNumbersStayAfterAnErrorAndSaySo() async {
        daemon.failure = .unreachable("gone")
        let stats = daemon.stats()
        await stats.load()
        #expect(StatsPhase(stats) == .failed("gone"))

        daemon.failure = nil
        daemon.add("Write", "user", minutes: 25)
        await stats.load()
        let summary = StatsSummary(stats)
        #expect(StatsPhase(stats) == .week(oldBecause: nil) && !summary.isEmpty)

        daemon.failure = .unreachable("gone")
        await stats.load()
        #expect(StatsPhase(stats) == .week(oldBecause: "gone"))
        #expect(StatsSummary(stats) == summary)
    }

    @Test func nowNamesWhatRunsAndWhenItEnds() async throws {
        daemon.run(label: "Review", leftMs: 10 * minute)
        let timer = daemon.timerModel()
        #expect(StatsNow(timer) == nil)
        timer.connect()
        defer { timer.disconnect() }
        for _ in 0..<400 where !timer.isOnline { try await Task.sleep(for: .milliseconds(5)) }
        var now = try #require(StatsNow(timer))
        #expect(now.time == "10:00" && now.title == "Review" && now.source == "agent:claude")
        #expect(now.end == .until(ms: noon + 10 * minute))

        daemon.run(.shortBreak, label: "Review", paused: true, leftMs: 3 * minute)
        try await timer.refresh(daemon)
        now = try #require(StatsNow(timer))
        #expect(now.title == "Short break" && now.end == .paused && now.time == "03:00")
    }

    @Test func theWeekIsReadAgainWhenTheLiveBlockChangesNotWhileItRuns() async throws {
        let timer = daemon.timerModel()
        var last = StatsReloadKey(timer)
        func changed() async throws -> Bool {
            try await timer.refresh(daemon)
            defer { last = StatsReloadKey(timer) }
            return StatsReloadKey(timer) != last
        }
        daemon.run(leftMs: 20 * minute)
        #expect(try await changed(), "started")
        daemon.nowMs += minute
        daemon.run(leftMs: 19 * minute)
        #expect(try await !changed(), "counting down")
        daemon.run(plannedMs: 30 * minute, leftMs: 24 * minute)
        #expect(try await changed(), "+5")
        daemon.run(leftMs: 25 * minute)
        #expect(try await changed(), "reset")
        daemon.run(paused: true, leftMs: 25 * minute)
        #expect(try await changed(), "paused")
        daemon.nowMs += minute
        #expect(try await !changed(), "still paused")
        daemon.timer = TimerState(status: .idle)
        #expect(try await changed(), "ended")
    }

    @Test func changesDuringAReadCauseOneMoreRead() async {
        let reloader = StatsReloader()
        var reads = 0
        await reloader.reload {
            reads += 1
            guard reads == 1 else { return }
            for _ in 0..<3 { await reloader.reload { Issue.record("two reads at once") } }
        }
        #expect(reads == 2)
        await reloader.reload { reads += 1 }
        #expect(reads == 3)
    }
}
