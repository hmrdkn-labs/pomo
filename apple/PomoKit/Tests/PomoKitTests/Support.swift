import Foundation
import PomoCoreFFI
import PomoLive
import PomoUI
@testable import PomoKit

struct TempDir {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("pomokit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    func remove() { try? FileManager.default.removeItem(at: url) }
}

/// A real Core in a temp dir on the loopback network.
func makeEngine(_ name: String, in dir: TempDir) async throws -> PomoEngine {
    try await PomoEngine.open(directory: dir.url.appendingPathComponent(name), deviceName: name, network: .local)
}

func eventually(timeout: Duration = .seconds(10), _ condition: @Sendable () async -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return await condition()
}

final class Collector<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [T] = []
    func add(_ item: T) { lock.withLock { items.append(item) } }
    var all: [T] { lock.withLock { items } }
}

extension CorePomoAPI {
    func start(_ kind: Kind = .focus, minutes: Int64 = 25, label: String? = nil) async throws -> TimerState {
        try await send(.start(kind: kind, plannedMs: minutes * 60_000, label: label, project: nil), source: nil).timer
    }
}

/// `eventually` for conditions that read main-actor state.
@MainActor
func eventuallyOnMain(timeout: Duration = .seconds(10), _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

/// Minutes in ms. (`optionalInt64 == 30 * 60_000` inside `#expect` evaluates false on this toolchain, so
/// compare against a typed value.)
func ms(_ minutes: Int64) -> Int64 { minutes * 60_000 }

/// The three things that show the Timer outside the app, each remembering the last it was told.
final class FakeOutside: NotificationScheduling, LiveActivityShowing, SnapshotWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var _pending: String?, _activity: [TimerState] = [], _snapshot: Status?
    /// Called at the start of every activity update, before it is recorded: a test can hold it there.
    let onUpdate: @Sendable (TimerState) async -> Void

    init(onUpdate: @escaping @Sendable (TimerState) async -> Void = { _ in }) { self.onUpdate = onUpdate }

    /// The block whose end notification is pending.
    var pending: String? { lock.withLock { _pending } }
    var activity: [TimerState] { lock.withLock { _activity } }
    var snapshot: Status? { lock.withLock { _snapshot } }

    func schedule(_ n: BlockEndNotification) async { lock.withLock { _pending = n.blockId } }
    func cancel() async { lock.withLock { _pending = nil } }
    func update(timer: TimerState, nowMs: Int64) async {
        await onUpdate(timer)
        lock.withLock { _activity.append(timer) }
    }
    func write(status: Status) async { lock.withLock { _snapshot = status } }

    func mirror(_ status: @escaping @Sendable () async -> Status?) -> TimerMirror {
        TimerMirror(status: status, notifications: self, activity: self, snapshots: self)
    }

    /// All three show `timer`.
    func shows(_ timer: TimerState) -> Bool {
        pending == (timer.status == .running ? timer.block?.id : nil)
            && activity.last?.status == timer.status && activity.last?.block?.id == timer.block?.id
            && snapshot?.timer.status == timer.status
    }
}
