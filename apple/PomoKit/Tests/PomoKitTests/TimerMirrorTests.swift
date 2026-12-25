import Foundation
import Testing
import PomoLive
import PomoUI
@testable import PomoKit

private final class Current: @unchecked Sendable {
    private let lock = NSLock()
    private var timer: TimerState
    init(_ status: TimerStatus) { timer = Self.timer(status) }
    func set(_ status: TimerStatus) { lock.withLock { timer = Self.timer(status) } }
    var status: Status {
        Status(nowMs: 1_800_000_000_000, timer: lock.withLock { timer }, today: Today(focusMs: 0, completedFocus: 0))
    }
    private static func timer(_ status: TimerStatus) -> TimerState {
        TimerState(status: status, block: Block(id: "b", kind: .focus, plannedMs: ms(25)), remainingMs: ms(10))
    }
}

struct TimerMirrorTests {
    /// The running state is still on its way to the Lock Screen when the block is paused. It must not arrive last.
    @Test(.timeLimit(.minutes(1))) func overlappingPassesEndOnTheNewestState() async {
        let current = Current(.running)
        let (gate, release) = AsyncStream<Void>.makeStream()
        let started = Collector<TimerStatus>()
        let outside = FakeOutside { timer in
            started.add(timer.status)
            if timer.status == .running { for await _ in gate { break } }
        }
        let mirror = outside.mirror { current.status }

        let first = Task { await mirror.reconcile() }
        #expect(await eventually { started.all == [.running] })
        current.set(.paused)
        let later = (0..<5).map { _ in
            Task {
                await mirror.reconcile()
                return outside.activity.last?.status  // What the caller sees when it returns.
            }
        }
        try? await Task.sleep(for: .milliseconds(50))
        release.finish()
        await first.value
        for task in later { #expect(await task.value == .paused, "a caller returned before its state was shown") }

        #expect(outside.shows(current.status.timer))
        #expect(outside.activity.count <= 6)
    }

    @Test(.timeLimit(.minutes(1))) func callersThatWaitTogetherShareOnePass() async {
        let current = Current(.running)
        let (gate, release) = AsyncStream<Void>.makeStream()
        let started = Collector<TimerStatus>()
        let outside = FakeOutside { timer in
            started.add(timer.status)
            for await _ in gate { break }
        }
        let mirror = outside.mirror { current.status }
        let first = Task { await mirror.reconcile() }
        #expect(await eventually { started.all.count == 1 })
        let later = (0..<20).map { _ in Task { await mirror.reconcile() } }
        try? await Task.sleep(for: .milliseconds(100))
        release.finish()
        await first.value
        for task in later { await task.value }
        #expect(outside.activity.count == 2)
    }
}
