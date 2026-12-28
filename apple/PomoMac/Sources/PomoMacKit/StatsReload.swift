import PomoUI

/// What the Timer knows that changes the week. The statistics are read again when it differs. It holds no running
/// time, so a block that only counts down reads nothing.
struct StatsReloadKey: Equatable {
    private var today: Today
    private var todayBlocks: [Block]
    private var resyncCount: Int
    private var blockId: String?
    private var label: String?
    private var project: String?
    private var status: TimerStatus
    /// Moves on resume, "+5" and reset, and stands still while the block runs.
    private var endsMs: Int64?

    @MainActor init(_ timer: TimerViewModel) {
        today = timer.today
        todayBlocks = timer.todayBlocks
        resyncCount = timer.resyncCount
        blockId = timer.block?.id
        label = timer.block?.label
        project = timer.block?.project
        status = timer.countdown.status
        endsMs = timer.countdown.endsMs
    }
}

/// One read at a time: a change during a read causes one more after it, so the last answer is never older than the
/// last change.
@MainActor final class StatsReloader {
    private var isReading = false
    private var isAskedAgain = false

    func reload(_ read: () async -> Void) async {
        isAskedAgain = true
        guard !isReading else { return }
        isReading = true
        defer { isReading = false }
        while isAskedAgain {
            isAskedAgain = false
            await read()
        }
    }
}
