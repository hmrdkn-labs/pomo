import Foundation
import Testing
@testable import PomoUI

/// A Daemon that keeps the live block and the labels it is sent.
private final class TimerDaemon: PomoAPI, @unchecked Sendable {
    let live = Box<Block?>(nil)
    let ended = Box<[Block]>([])
    let sent = Box<[Command]>([])
    let refuses = Box(false)

    var labels: [Command] { sent.value.filter { if case .label = $0 { true } else { false } } }

    func begin(_ id: String, _ label: String?, source: String = "agent:claude", kind: Kind = .focus) {
        end()
        live.value = Block(id: id, kind: kind, label: label, source: source, startedMs: 1, plannedMs: 1_500_000)
    }
    func end(_ outcome: String = "completed") {
        guard var b = live.value else { return }
        b.phase = "ended"; b.outcome = outcome; b.endedMs = 2
        ended.value.insert(b, at: 0)
        live.value = nil
    }
    private var timer: TimerState {
        live.value.map { TimerState(status: .running, block: $0, remainingMs: 60_000) } ?? TimerState(status: .idle)
    }
    func status() async throws -> Status {
        Status(nowMs: 1_000_000, timer: timer, today: Today(focusMs: 0, completedFocus: 0))
    }
    func send(_ command: Command, source: String?) async throws -> CommandResult {
        sent.value.append(command)
        if refuses.value { throw APIError(status: 409, code: "invalid_state", message: "no") }
        switch command {
        case let .start(kind, _, label, _): begin("mine-\(sent.value.count)", label, source: "user", kind: kind)
        case .stop: end("abandoned")
        case let .label(id, label):
            try await Task.sleep(for: .milliseconds(20))  // long enough for a second commit to meet the first
            if live.value?.id == id { live.value?.label = label }
            if let i = ended.value.firstIndex(where: { $0.id == id }) { ended.value[i].label = label }
        default: break
        }
        return CommandResult(timer: timer, replayed: false)
    }
    func stats(fromMs: Int64?, toMs: Int64?, tzOffsetMin: Int, groupBy: StatsGroupBy) async throws -> Stats { Stats() }
    func blocks(fromMs: Int64?, toMs: Int64?, limit: Int?) async throws -> [Block] { ended.value }
    func stream() -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { $0.yield(.opened) }
    }
}

@MainActor @Suite struct LabelDraftTests {
    private let daemon = TimerDaemon()

    private func online() async -> TimerViewModel {
        let daemon = daemon
        let m = TimerViewModel(
            settings: PomoSettings(defaults: UserDefaults(suiteName: "pomo-test-\(UUID().uuidString)")!),
            connector: { daemon }, clock: { 1_000_000 }, runTicker: false, resyncInterval: .seconds(3600))
        m.connect()
        #expect(await waitUntil { m.isOnline && m.resyncCount == 1 })
        return m
    }

    @Test func typedThenAnAgentsBlockThenIdleBringsTheTextBack() async throws {
        let m = await online(); defer { m.disconnect() }
        m.labelDraft = "essay"
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        #expect(m.labelDraft == "sync tests")
        // A break follows at once, then a second block: the text waits through all of them.
        daemon.begin("a2", nil, kind: .shortBreak); try await m.refresh(daemon)
        #expect(m.labelDraft == "")
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft == "essay")
        daemon.begin("a3", "more tests"); try await m.refresh(daemon)
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft == "essay")
        #expect(daemon.labels.isEmpty)
        await m.start()
        #expect(m.block?.label == "essay")
    }

    @Test func aStartFromHereUsesTheText() async throws {
        let m = await online(); defer { m.disconnect() }
        m.labelDraft = "essay"
        await m.start()
        #expect(m.block?.label == "essay")
        // Used up: renaming the block and ending it does not bring the first text back.
        m.labelDraft = "essay, part two"
        await m.commitLabel()
        await m.stop()
        #expect(m.labelDraft == "essay, part two")
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft != "essay" && m.labelDraft != "essay, part two")
    }

    @Test func aRefusedStartKeepsTheText() async throws {
        let m = await online(); defer { m.disconnect() }
        m.labelDraft = "essay"
        daemon.refuses.value = true
        await m.start()
        #expect(m.labelDraft == "essay")
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft == "essay")
    }

    @Test func aRefusalIsForgottenWithTheNextBlock() async throws {
        let m = await online(); defer { m.disconnect() }
        daemon.refuses.value = true
        await m.start()
        try await m.refresh(daemon)
        #expect(m.lastError == "no")
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        #expect(m.lastError == nil)
    }

    @Test func textTypedDuringABlockBelongsToThatBlock() async throws {
        let m = await online(); defer { m.disconnect() }
        m.labelDraft = "essay"
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        m.labelDraft = "sync tests, second half"
        try await m.refresh(daemon)
        #expect(m.labelDraft == "sync tests, second half")
        // It ends before the text was saved: the text goes to that block, the field gets the idle text back.
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft == "essay")
        #expect(await waitUntil { daemon.ended.value.first?.label == "sync tests, second half" })
        #expect(daemon.labels == [.label(blockId: "a1", label: "sync tests, second half")])
    }

    /// Two late texts in a row: the last one typed is the one that stays.
    @Test func lateTextsForAnEndedBlockKeepTheirOrder() async throws {
        let m = await online(); defer { m.disconnect() }
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        m.type("sync tests 2", for: "a1")
        daemon.begin("a2", "release notes"); try await m.refresh(daemon)
        m.type("sync tests 24", for: "a1")
        #expect(await waitUntil { daemon.ended.value.first?.label == "sync tests 24" })
        #expect(m.labelDraft == "release notes" && daemon.live.value?.label == "release notes")
    }

    /// The model has the new block before the view has drawn it, so the old field still writes.
    @Test(arguments: ["agent:claude", "user"])
    func typingOnWhileABlockStartsElsewhereNeverReachesIt(source: String) async throws {
        let m = await online(); defer { m.disconnect() }
        m.type("essay", for: nil)
        daemon.begin("a1", "sync tests", source: source); try await m.refresh(daemon)
        m.type("essay, part two", for: nil)
        await m.commitLabel(of: nil)
        #expect(m.labelDraft == "sync tests")
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft == "essay, part two")
        #expect(daemon.labels.isEmpty)
        #expect(daemon.ended.value.first?.label == "sync tests")
    }

    @Test func typingOnInABlockThatWasReplacedNamesThatBlock() async throws {
        let m = await online(); defer { m.disconnect() }
        m.type("essay", for: nil)
        await m.start()
        let mine = try #require(m.block?.id)
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        m.type("essay, part two", for: mine)
        await m.commitLabel(of: mine)
        #expect(m.labelDraft == "sync tests")
        #expect(await waitUntil { daemon.ended.value.first?.label == "essay, part two" })
        #expect(daemon.labels == [.label(blockId: mine, label: "essay, part two")])
        #expect(daemon.live.value?.label == "sync tests")
    }

    /// A text field writes its text once more when it goes away. After a start from here that text is used up.
    @Test func theLastWriteOfAFieldThatGoesAwayIsNotNewText() async throws {
        let m = await online(); defer { m.disconnect() }
        m.type("essay", for: nil)
        await m.start()
        m.type("essay", for: nil)
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        daemon.end(); try await m.refresh(daemon)
        #expect(m.labelDraft != "essay")
        #expect(daemon.labels.isEmpty)
    }

    @Test func committingSendsOnlyAChange() async throws {
        let m = await online(); defer { m.disconnect() }
        m.labelDraft = "essay"
        await m.commitLabel()  // idle: there is no block to name
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        await m.commitLabel()
        #expect(daemon.labels.isEmpty)
        m.labelDraft = "renamed"
        async let onReturn: Void = m.commitLabel()
        async let onFocusLoss: Void = m.commitLabel()
        _ = await (onReturn, onFocusLoss)
        await m.commitLabel()
        #expect(daemon.labels == [.label(blockId: "a1", label: "renamed")])
    }

    @Test func aLabelChangedElsewhereIsFollowedAndNotSentBack() async throws {
        let m = await online(); defer { m.disconnect() }
        daemon.begin("a1", "sync tests"); try await m.refresh(daemon)
        daemon.live.value?.label = "sync tests, all green"; try await m.refresh(daemon)
        #expect(m.labelDraft == "sync tests, all green")
        await m.commitLabel()
        #expect(daemon.labels.isEmpty)
    }
}

@MainActor @Suite struct TodayBlocksTests {
    @Test func finishedFocusBlocksOfTodayNewestFirst() async throws {
        let day = StatsRange.dayMs, hour: Int64 = 3_600_000
        func block(_ id: String, _ startedMs: Int64, _ kind: Kind = .focus, _ outcome: String? = "completed") -> Block {
            Block(id: id, kind: kind, startedMs: startedMs, plannedMs: 1, phase: outcome == nil ? "running" : "ended", outcome: outcome)
        }
        var status = running(60_000, now: 10 * day + 12 * hour)
        status.timer.block?.startedMs = 10 * day + 11 * hour
        let api = FakeAPI(status)
        api.recentBox.value = [
            block("live", 10 * day + 11 * hour, .focus, nil), block("skipped", 10 * day + 10 * hour, .focus, "skipped"),
            block("break", 10 * day + 9 * hour, .shortBreak), block("first", 10 * day - 2 * hour),
            block("yesterday", 10 * day - 2 * hour - 1),
        ]
        let settings = PomoSettings(defaults: UserDefaults(suiteName: "pomo-test-\(UUID().uuidString)")!)
        // Midnight is at 22:00 UTC.
        let m = TimerViewModel(settings: settings, connector: { api }, clock: { 0 }, runTicker: false, tzOffsetMin: { 120 })
        try await m.refresh(api)
        #expect(m.todayBlocks.map(\.id) == ["skipped", "first"])
        #expect(m.lastBlock == nil)  // a block is live
        api.statusBox.value.timer = TimerState(status: .idle, nextKind: .focus)
        try await m.refresh(api)
        #expect(m.todayBlocks.map(\.id) == ["skipped", "first"])
        #expect(m.lastBlock?.id == "live")
    }
}
