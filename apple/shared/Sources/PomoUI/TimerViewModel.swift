import Foundation
import Observation

public struct BlockEndNotice: Equatable, Sendable {
    public var kind: Kind
    public var label: String?
}

/// Retry delays for reconnecting to the Daemon.
public enum Backoff {
    public static let steps: [Double] = [0.5, 1, 2, 4, 8, 15, 30]
    public static func delay(attempt: Int) -> Duration {
        .milliseconds(Int(steps[min(max(attempt, 0), steps.count - 1)] * 1000))
    }
}

public enum Glyph: Equatable, Sendable {
    case idle, focus, breakTime, paused, offline

    public var symbol: String {
        switch self {
        case .idle: "circle"
        case .focus: "circle.fill"
        case .breakTime: "cup.and.saucer.fill"
        case .paused: "pause.fill"
        case .offline: "exclamationmark.circle"
        }
    }
}

public enum Connection: Equatable, Sendable {
    case connecting
    case online
    case offline(String)
}

@MainActor @Observable
public final class TimerViewModel {
    public private(set) var connection: Connection = .connecting
    public private(set) var countdown: Countdown = .idle
    public private(set) var block: Block?
    public private(set) var nextKind: Kind = .focus
    public private(set) var today = Today(focusMs: 0, completedFocus: 0)
    public private(set) var lastBlock: Block?
    /// Today's finished focus blocks, newest first, however they ended.
    public private(set) var todayBlocks: [Block] = []
    public private(set) var nowMs: Int64
    public private(set) var lastError: String?
    /// Bumped whenever state was refetched wholesale: the stream (re)opened or the Daemon sent `pomo.resync`.
    /// Views showing data this model does not own (statistics) reload on change.
    public private(set) var resyncCount = 0
    /// The text in the label field. During a block it is that block's label; while idle it is what the next block
    /// started here will be called.
    public var labelDraft = ""
    public var kindOverride: Kind?

    public let settings: PomoSettings

    @ObservationIgnored private let connector: @Sendable () async throws -> any PomoAPI
    @ObservationIgnored private let clock: @Sendable () -> Int64
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private let runTicker: Bool
    @ObservationIgnored private let resyncInterval: Duration
    @ObservationIgnored private var api: (any PomoAPI)?
    @ObservationIgnored private var runTask: Task<Void, Never>?
    /// The block `labelDraft` belongs to; nil while idle.
    @ObservationIgnored private var draftBlockId: String?
    /// What this model last put into `labelDraft`. A different text was typed.
    @ObservationIgnored private var givenLabel = ""
    /// Text typed while idle that no start has used, kept while a block started elsewhere is live.
    @ObservationIgnored private var unusedLabel: String?
    /// The block whose text just left `labelDraft`, and that text.
    @ObservationIgnored private var leftDraft: (blockId: String?, text: String)?
    @ObservationIgnored private var lateLabels: Task<Void, Never>?
    /// The label on its way to the Daemon, so that Return and the loss of focus that follows send it once.
    @ObservationIgnored private var sendingLabel: String?
    @ObservationIgnored private let tzOffsetMin: @Sendable () -> Int
    /// Called when a `pomo.block_end` event arrives.
    @ObservationIgnored public var onBlockEnd: (@MainActor (BlockEndNotice) -> Void)?
    /// Called just before this app issues a `start` command (lazy notification permission).
    @ObservationIgnored public var onWillStart: (@MainActor () -> Void)?

    public init(
        settings: PomoSettings,
        connector: @escaping @Sendable () async throws -> any PomoAPI,
        clock: @escaping @Sendable () -> Int64 = { PomoUI.nowMs() },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        runTicker: Bool = true,
        resyncInterval: Duration = .seconds(30),
        tzOffsetMin: @escaping @Sendable () -> Int = { TimeZone.current.secondsFromGMT() / 60 }
    ) {
        self.settings = settings
        self.connector = connector
        self.clock = clock
        self.sleep = sleep
        self.runTicker = runTicker
        self.resyncInterval = resyncInterval
        self.tzOffsetMin = tzOffsetMin
        self.nowMs = clock()
    }

    // MARK: Derived display state

    public var isOnline: Bool { connection == .online }
    public var isLive: Bool { countdown.status != .idle }

    public var glyph: Glyph {
        if case .offline = connection { return .offline }
        switch countdown.status {
        case .idle: return .idle
        case .paused: return .paused
        case .running:
            if isFinishedLocally { return .idle }
            return countdown.kind?.isBreak == true ? .breakTime : .focus
        }
    }

    /// Text beside the glyph in the menu bar: `mm:ss` while a block is live, empty when idle or offline.
    public var menuTitle: String {
        guard isOnline, isLive else { return "" }
        return countdown.display(at: nowMs)
    }

    public var display: String { countdown.display(at: nowMs) }

    public var isFinishedLocally: Bool {
        countdown.status == .running && countdown.remainingMs(at: nowMs) == 0
    }

    public var effectiveKind: Kind { kindOverride ?? nextKind }

    public var phaseName: String {
        switch countdown.status {
        case .idle: return "Ready"
        case .paused: return "Paused"
        case .running: return isFinishedLocally ? "Completed" : (countdown.kind?.title ?? "Focus")
        }
    }

    public var phaseDetail: String? {
        guard countdown.status == .paused, let k = countdown.kind else { return nil }
        return k.title
    }

    public var sourceTag: String? { block.flatMap { PomoUI.sourceTag($0.source) } }
    public var sourceByline: String? { block.flatMap { PomoUI.sourceByline($0.source) } }

    public var lastBlockSummary: String? {
        guard countdown.status == .idle, let b = lastBlock, let outcome = b.outcome else { return nil }
        return "Last: \(b.kind.title.lowercased()) \(outcome)"
    }

    public var accessibilityTime: String {
        let secs = countdown.remainingMs(at: nowMs) / 1000
        let m = secs / 60, s = secs % 60
        return "\(m) minutes \(s) seconds remaining"
    }

    /// What VoiceOver says when `phaseName` has changed from `old`. A pause and a resume come with the time left.
    public func announcement(after old: String) -> String {
        switch countdown.status {
        case .paused: "Paused, \(accessibilityTime)"
        case .running where isFinishedLocally: "Block completed"
        case .running where old == "Paused": "Resumed, \(accessibilityTime)"
        case .idle, .running: phaseName
        }
    }

    // MARK: Lifecycle

    public func connect() {
        guard runTask == nil else { return }
        runTask = Task { await run() }
    }

    public func retry() {
        runTask?.cancel()
        runTask = nil
        connection = .connecting
        connect()
    }

    public func disconnect() {
        runTask?.cancel()
        runTask = nil
    }

    public func tick() {
        if countdown.status == .running { nowMs = clock() }
    }

    func run() async {
        var attempt = 0
        while !Task.isCancelled {
            do {
                let api = try await connector()
                self.api = api
                try await refresh(api)
                connection = .online
                attempt = 0
                try await session(api)
                try await sleep(.seconds(1))  // stream closed cleanly; reconnect
            } catch is CancellationError {
                return
            } catch {
                api = nil
                connection = .offline(error.localizedDescription)
                do { try await sleep(Backoff.delay(attempt: attempt)) } catch { return }
                attempt += 1
            }
        }
    }

    private func session(_ api: any PomoAPI) async throws {
        let resync = Task { @MainActor in try? await self.resyncLoop(api) }
        let ticker = Task { @MainActor in
            if self.runTicker { try? await self.tickLoop() }
        }
        defer { resync.cancel(); ticker.cancel() }
        try await listen(api)
    }

    private func listen(_ api: any PomoAPI) async throws {
        for try await event in api.stream() {
            switch event {
            case .opened:
                try await refresh(api)
                resyncCount += 1
            case let .message(m) where m.event == "pomo.resync":
                // This client fell behind and events were dropped: same as a reconnect.
                try await refresh(api)
                resyncCount += 1
            case let .message(m):
                if m.event == "pomo.block_end", let d = m.data.data(using: .utf8),
                   let end = try? Self.decoder.decode(BlockEnd.self, from: d)
                {
                    let known = block?.id == end.blockId ? block : nil
                    onBlockEnd?(BlockEndNotice(kind: known?.kind ?? .focus, label: known?.label))
                }
                try await refresh(api)
            }
        }
    }

    private func resyncLoop(_ api: any PomoAPI) async throws {
        while true {
            try await sleep(resyncInterval)
            try await refresh(api)
        }
    }

    private func tickLoop() async throws {
        while true {
            tick()
            let ms = countdown.msUntilNextTick(at: nowMs).map { $0 + 5 } ?? 1000
            try await sleep(.milliseconds(ms))
        }
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    // MARK: State

    public func refresh(_ api: any PomoAPI) async throws {
        let s = try await api.status()
        let dayStart = StatsRange.dayStart(nowMs: s.nowMs, tzOffsetMin: tzOffsetMin())
        async let sinceMidnight = try? api.blocks(fromMs: dayStart, toMs: dayStart + StatsRange.dayMs, limit: 1000)
        var recent: [Block] = []
        if s.timer.status == .idle { recent = (try? await api.blocks(fromMs: nil, toMs: nil, limit: 100)) ?? [] }
        let today = await sinceMidnight
        apply(s, recent: recent)
        if let today {
            todayBlocks = today.filter { $0.kind == .focus && $0.outcome != nil }.sorted { $0.startedMs > $1.startedMs }
        }
    }

    func apply(_ s: Status, recent: [Block] = []) {
        // What went wrong with one state says nothing about the next.
        if s.timer.block?.id != block?.id || s.timer.status != countdown.status { lastError = nil }
        countdown = Countdown(timer: s.timer, nowMs: s.nowMs)
        block = s.timer.block
        let idle = s.timer.status == .idle
        nextKind = idle
            ? Cadence.nextKind(recent: recent, every: settings.longBreakEvery, fallback: s.timer.nextKind)
            : s.timer.nextKind
        today = s.today
        lastBlock = idle ? recent.first : nil
        nowMs = clock()
        updateDraft()
        if !idle { kindOverride = nil }
    }

    /// Keeps `labelDraft` with the block it belongs to when the block or its label changes.
    private func updateDraft() {
        let typed = labelDraft != givenLabel
        if block?.id == draftBlockId {
            // The label was changed elsewhere: follow it, unless this field is being edited.
            guard let block else { return }
            givenLabel = block.label ?? ""
            if !typed { labelDraft = givenLabel }
            return
        }
        if typed {
            if let ended = draftBlockId {
                // Typed during a block that is over: the text is still that block's.
                let text = labelDraft
                if sendingLabel != text { sendLate(text, to: ended) }
            } else {
                unusedLabel = labelDraft
            }
        }
        leftDraft = (draftBlockId, labelDraft)
        draftBlockId = block?.id
        if let block {
            givenLabel = block.label ?? ""
            labelDraft = givenLabel
        } else if let unused = unusedLabel {
            // Counts as typed, so it also survives the next block started elsewhere.
            unusedLabel = nil
            givenLabel = ""
            labelDraft = unused
        } else {
            givenLabel = labelDraft
        }
    }

    /// Text from a field that was drawn for `blockId` (nil while idle). A key can still reach that field after another
    /// block went live and before the field is drawn again: the text then goes where it was meant to go, never to the
    /// new block.
    public func type(_ text: String, for blockId: String?) {
        if blockId == draftBlockId {
            labelDraft = text
            return
        }
        // A field that is taken away reports its last text once more.
        if let left = leftDraft, left.blockId == blockId, left.text == text { return }
        leftDraft = (blockId, text)
        if let blockId {
            sendLate(text, to: blockId)
        } else {
            unusedLabel = text
        }
    }

    /// Labels for a block that is over, one after the other, so that the last one typed is the one that stays.
    private func sendLate(_ text: String, to blockId: String) {
        lateLabels = Task { [before = lateLabels] in
            await before?.value
            await perform(.label(blockId: blockId, label: text))
        }
    }

    // MARK: Commands

    public func start() async {
        let kind = effectiveKind
        let label = labelDraft
        onWillStart?()
        let started = await perform(.start(kind: kind, plannedMs: settings.plannedMs(for: kind), label: label, project: nil))
        if started, unusedLabel == label { unusedLabel = nil }
        kindOverride = nil
    }

    public func pause() async { await perform(.pause) }
    public func resume() async { await perform(.resume) }
    public func extend(minutes: Int = 5) async { await perform(.extend(addMs: Int64(minutes) * 60_000)) }
    public func skip() async { await perform(.skip) }
    public func reset() async { await perform(.reset) }
    public func stop() async { await perform(.stop) }

    /// Saves the text typed during a block as its label. Sends nothing while idle or when nothing changed, so it can
    /// be called on Return, when the field loses focus and when the panel closes.
    public func commitLabel() async {
        let label = labelDraft
        guard let id = draftBlockId, label != givenLabel, label != sendingLabel else { return }
        sendingLabel = label
        await perform(.label(blockId: id, label: label))
        if sendingLabel == label { sendingLabel = nil }
    }

    /// The same from a field that was made for `blockId`. When another block is live, `type(_:for:)` and the
    /// change of block have already sent the text.
    public func commitLabel(of blockId: String?) async {
        if blockId == draftBlockId { await commitLabel() }
    }

    public func togglePause() async {
        switch countdown.status {
        case .running: await pause()
        case .paused: await resume()
        case .idle: await start()
        }
    }

    /// True when the Daemon accepted the command.
    @discardableResult
    func perform(_ command: Command) async -> Bool {
        guard let api else {
            lastError = "Daemon is not connected"
            return false
        }
        do {
            let r = try await api.send(command, source: nil)
            lastError = nil
            if r.timer.status != .idle { apply(Status(nowMs: clock(), timer: r.timer, today: today)) }
            try? await refresh(api)
            return true
        } catch let e as APIError {
            try? await refresh(api)
            lastError = e.message
        } catch is CancellationError {
        } catch {
            lastError = error.localizedDescription
            connection = .offline(error.localizedDescription)
            retry()
        }
        return false
    }
}
