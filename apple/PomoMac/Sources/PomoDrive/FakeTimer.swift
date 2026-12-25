import Foundation
import PomoUI

/// The timer's rules in this process, in place of the Daemon. It never touches real data.
final class FakeTimer: PomoAPI, DevicesAPI, @unchecked Sendable {
    private let lock = NSLock()
    private var status_ = TimerStatus.idle
    private var live: Block?
    private var remaining: Int64 = 0
    private var since: Int64 = 0
    private var ended: [Block] = []
    private var today_ = Today(focusMs: 75 * 60_000, completedFocus: 3)
    private var commands: [Command] = []
    private var down: String?
    private var refuses = false
    private var waits = false
    private var listeners: [AsyncThrowingStream<StreamEvent, Error>.Continuation] = []

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    // MARK: What a step sets and reads

    var sent: [Command] { locked { commands } }
    var liveLabel: String? { locked { live?.label } }
    var isRunning: Bool { locked { status_ == .running } }
    var isPaused: Bool { locked { status_ == .paused } }
    var isIdle: Bool { locked { live == nil } }
    var refusesCommands: Bool {
        get { locked { refuses } }
        set { locked { refuses = newValue } }
    }

    /// Leaves every question for the state open.
    var keepsWaiting: Bool {
        get { locked { waits } }
        set { locked { waits = newValue } }
    }

    /// A block started on another device or by an agent.
    func begin(_ label: String?, source: String = "agent:claude", kind: Kind = .focus, minutes: Int64 = 25, left: Int64? = nil) {
        locked { start(Block(id: UUID().uuidString, kind: kind, label: label, source: source, startedMs: nowMs(), plannedMs: minutes * 60_000), left: left) }
        tell()
    }

    func finish(_ outcome: String = "completed") {
        locked { end(outcome) }
        tell()
    }

    func pauseElsewhere() {
        locked { pause() }
        tell()
    }

    func setToday(_ today: Today) { locked { today_ = today } }

    func fail(_ message: String?) {
        let all = locked { down = message; return message == nil ? [] : listeners }
        for listener in all { listener.finish(throwing: ConnectionError.unreachable(message ?? "")) }
    }

    // MARK: Rules, with the lock held

    private func start(_ block: Block, left: Int64?) {
        end("completed")
        live = block
        status_ = .running
        remaining = left ?? block.plannedMs
        since = nowMs()
    }

    private func end(_ outcome: String) {
        guard var block = live else { return }
        block.outcome = outcome
        block.endedMs = nowMs()
        ended.insert(block, at: 0)
        live = nil
        status_ = .idle
    }

    private func left() -> Int64 { status_ == .running ? max(0, remaining - (nowMs() - since)) : remaining }

    private func pause() {
        remaining = left()
        status_ = .paused
    }

    private var state: TimerState {
        TimerState(status: status_, block: live, remainingMs: live == nil ? nil : left(), nextKind: .focus)
    }

    private func tell() {
        for listener in locked({ listeners }) { listener.yield(.message(SSEMessage(event: "pomo.event", data: "{}"))) }
    }

    // MARK: PomoAPI

    private func answer<T>(_ body: () throws -> T) throws -> T {
        try locked {
            if let down { throw ConnectionError.unreachable(down) }
            return try body()
        }
    }

    func status() async throws -> Status {
        while keepsWaiting { try await Task.sleep(for: .milliseconds(20)) }
        return try answer { Status(nowMs: nowMs(), timer: state, today: today_) }
    }

    func send(_ command: Command, source: String?) async throws -> CommandResult {
        try answer {
            commands.append(command)
            if refuses { throw APIError(status: 409, code: "invalid_state", message: "The timer had already stopped.") }
            switch command {
            case let .start(kind, planned, label, project):
                start(Block(id: UUID().uuidString, kind: kind, label: label, project: project, startedMs: nowMs(), plannedMs: planned), left: nil)
            case .pause: pause()
            case .resume:
                since = nowMs()
                status_ = .running
            case let .extend(ms):
                remaining += ms
                live?.plannedMs += ms
            case .reset:
                remaining = live?.plannedMs ?? 0
                since = nowMs()
            case .skip: end("skipped")
            case .stop: end("abandoned")
            case let .label(id, label):
                if live?.id == id { live?.label = label }
                if let i = ended.firstIndex(where: { $0.id == id }) { ended[i].label = label }
            }
            return CommandResult(timer: state, replayed: false)
        }
    }

    func stats(fromMs: Int64?, toMs: Int64?, tzOffsetMin: Int, groupBy: StatsGroupBy) async throws -> Stats { try answer { Stats() } }

    func blocks(fromMs: Int64?, toMs: Int64?, limit: Int?) async throws -> [Block] { try answer { ended } }

    func stream() -> AsyncThrowingStream<StreamEvent, Error> {
        let (stream, listener) = AsyncThrowingStream<StreamEvent, Error>.makeStream()
        locked { listeners.append(listener) }
        listener.yield(.opened)
        return stream
    }

    // MARK: DevicesAPI

    func devices() async throws -> DevicesList { DevicesList(deviceId: "0123456789abcdef", name: "This Mac") }
    func pairOffer() async throws -> PairOffer { throw ConnectionError.unreachable("no pairing here") }
    func pairJoin(ticket: String, name: String?) async throws -> DeviceInfo { throw ConnectionError.unreachable("no pairing here") }
    func sync(deviceId: String?) async throws -> [PeerSync] { [] }
    func revoke(deviceId: String) async throws -> DeviceInfo { throw ConnectionError.unreachable("no pairing here") }
}
